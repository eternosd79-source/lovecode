import { createClient } from "npm:@supabase/supabase-js@2.120.0";
import {
  collectPrivatePhotoReferences,
  isOldUnreferencedPhoto,
} from "../_shared/photo-retention.ts";

const PRIVATE_BUCKET = "gift_photos_private";
const RETENTION_DAYS = 90;
const PAGE_SIZE = 500;
const STORAGE_PAGE_SIZE = 1000;
const DELETE_BATCH_SIZE = 100;
const PRIVATE_NAME =
  /^gift_photo_[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\.(?:jpg|jpeg|png|webp|gif)$/i;

function jsonResponse(body: Record<string, unknown>, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store, max-age=0",
      "Pragma": "no-cache",
    },
  });
}

async function readReferences(supabase: any): Promise<Set<string>> {
  const rows: Array<Record<string, unknown>> = [];

  for (let offset = 0; ; offset += PAGE_SIZE) {
    const { data, error } = await supabase
      .from("orders")
      .select("id,photo_urls,dynamic_texts")
      .order("id", { ascending: true })
      .range(offset, offset + PAGE_SIZE - 1);
    if (error || !Array.isArray(data)) {
      throw new Error("Could not verify current order photo references");
    }
    rows.push(...data);
    if (data.length < PAGE_SIZE) break;
  }

  for (let offset = 0; ; offset += PAGE_SIZE) {
    const { data, error } = await supabase
      .from("Pedidos")
      .select("id,url_foto")
      .order("id", { ascending: true })
      .range(offset, offset + PAGE_SIZE - 1);
    if (error || !Array.isArray(data)) {
      throw new Error("Could not verify legacy order photo references");
    }
    rows.push(...data);
    if (data.length < PAGE_SIZE) break;
  }

  return collectPrivatePhotoReferences(rows);
}

async function listPrivateFiles(supabase: any): Promise<Array<Record<string, unknown>>> {
  const files: Array<Record<string, unknown>> = [];
  for (let offset = 0; ; offset += STORAGE_PAGE_SIZE) {
    const { data, error } = await supabase.storage.from(PRIVATE_BUCKET).list("", {
      limit: STORAGE_PAGE_SIZE,
      offset,
      sortBy: { column: "created_at", order: "asc" },
    });
    if (error || !Array.isArray(data)) {
      throw new Error("Could not enumerate private gift photos");
    }
    files.push(...data);
    if (data.length < STORAGE_PAGE_SIZE) break;
  }
  return files;
}

Deno.serve(async (req) => {
  if (req.headers.has("origin")) {
    return jsonResponse({ error: "Server-to-server requests only" }, 403);
  }
  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  const expectedSecret = Deno.env.get("EDGE_SHARED_SECRET") || "";
  const suppliedSecret = req.headers.get("x-edge-secret") || "";
  if (!expectedSecret) {
    console.error("Private photo cleanup worker is not configured.");
    return jsonResponse({ error: "Photo cleanup is not configured" }, 503);
  }
  if (!constantTimeEqual(suppliedSecret, expectedSecret)) {
    return jsonResponse({ error: "Unauthorized worker request" }, 401);
  }

  const contentLength = Number(req.headers.get("content-length") || "0");
  if (!Number.isSafeInteger(contentLength) || contentLength < 0 ||
      contentLength > 1024) {
    return jsonResponse({ error: "Invalid request size" }, 413);
  }

  let body: unknown = {};
  try {
    body = await req.json();
  } catch {
    return jsonResponse({ error: "Invalid JSON body" }, 400);
  }
  if (body === null || typeof body !== "object" || Array.isArray(body) ||
      ((body as Record<string, unknown>).dry_run !== undefined &&
        typeof (body as Record<string, unknown>).dry_run !== "boolean")) {
    return jsonResponse({ error: "Invalid cleanup request" }, 400);
  }

  // Safe by default: normal/manual calls only report candidates.
  const dryRun = (body as Record<string, unknown>).dry_run !== false;
  if (!dryRun && Deno.env.get("PHOTO_CLEANUP_ENABLED") !== "true") {
    return jsonResponse({ error: "Photo deletion is disabled until explicitly enabled" }, 403);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL") || "";
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "";
  if (!supabaseUrl || !serviceRoleKey) {
    console.error("Private photo cleanup worker is missing server credentials.");
    return jsonResponse({ error: "Photo cleanup is not configured" }, 503);
  }

  const supabase = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  try {
    const references = await readReferences(supabase);
    const files = await listPrivateFiles(supabase);
    const now = Date.now();
    const candidates: string[] = [];
    let referencedCount = 0;
    let retainedCount = 0;

    for (const file of files) {
      // Storage list may include folders, which do not have a file UUID.
      if (typeof file.id !== "string" || typeof file.name !== "string" ||
          !PRIVATE_NAME.test(file.name)) {
        retainedCount += 1;
        continue;
      }
      const createdAt = typeof file.created_at === "string"
        ? file.created_at
        : file.updated_at;

      if (references.has(file.name)) {
        referencedCount += 1;
      } else if (isOldUnreferencedPhoto(createdAt, false, now, RETENTION_DAYS)) {
        candidates.push(file.name);
      } else {
        retainedCount += 1;
      }
    }

    if (dryRun) {
      return jsonResponse({
        dry_run: true,
        retention_days: RETENTION_DAYS,
        scanned_objects: files.length,
        referenced_objects: referencedCount,
        retained_objects: retainedCount,
        candidate_objects: candidates.length,
        deleted_objects: 0,
      }, 200);
    }

    let deleted = 0;
    for (let offset = 0; offset < candidates.length; offset += DELETE_BATCH_SIZE) {
      const batch = candidates.slice(offset, offset + DELETE_BATCH_SIZE);
      // Remove through the Supabase Storage API. Never delete storage.objects rows with SQL.
      const { error } = await supabase.storage.from(PRIVATE_BUCKET).remove(batch);
      if (error) {
        console.error("Storage API rejected a private photo cleanup batch.");
        return jsonResponse({ error: "Private photo cleanup was incomplete" }, 502);
      }
      deleted += batch.length;
    }

    return jsonResponse({
      dry_run: false,
      retention_days: RETENTION_DAYS,
      scanned_objects: files.length,
      referenced_objects: referencedCount,
      retained_objects: retainedCount,
      candidate_objects: candidates.length,
      deleted_objects: deleted,
    }, 200);
  } catch (_error) {
    // On any uncertainty, abort without deleting anything.
    console.error("Private photo cleanup aborted before safe reference check completed.");
    return jsonResponse({ error: "Photo cleanup could not verify references safely" }, 503);
  }
});

function constantTimeEqual(left: string, right: string): boolean {
  if (!left || !right || left.length !== right.length) return false;
  let mismatch = 0;
  for (let index = 0; index < left.length; index++) {
    mismatch |= left.charCodeAt(index) ^ right.charCodeAt(index);
  }
  return mismatch === 0;
}
