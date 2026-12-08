const PRIVATE_BUCKET = "gift_photos_private";
const PRIVATE_PHOTO_NAME =
  /^gift_photo_[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\.(?:jpg|jpeg|png|webp|gif)$/i;

function getPrivatePhotoPath(value: unknown): string | null {
  if (typeof value !== "string" || value.length > 4096) return null;

  let path = "";
  if (value.startsWith(`storage://${PRIVATE_BUCKET}/`)) {
    path = value.slice(`storage://${PRIVATE_BUCKET}/`.length);
  } else if (/^https:\/\//i.test(value)) {
    try {
      const url = new URL(value);
      const segments = url.pathname.split("/").filter(Boolean);
      const index = segments.findIndex((segment, position) =>
        segment === PRIVATE_BUCKET &&
        position >= 3 &&
        segments[position - 2] === "object" &&
        ["sign", "public", "authenticated"].includes(segments[position - 1])
      );
      if (index >= 0) {
        path = segments.slice(index + 1).map(decodeURIComponent).join("/");
      }
    } catch {
      return null;
    }
  }

  if (!path || path.includes("/") || path.includes("\\") || path.includes("..")) {
    return null;
  }
  return PRIVATE_PHOTO_NAME.test(path) ? path : null;
}

export function collectPrivatePhotoReferences(
  records: Array<Record<string, unknown>>,
): Set<string> {
  const references = new Set<string>();

  for (const record of records) {
    const photoUrls = Array.isArray(record.photo_urls) ? record.photo_urls : [];
    for (const value of photoUrls) {
      const path = getPrivatePhotoPath(value);
      if (path) references.add(path);
    }

    const dynamicTexts = record.dynamic_texts &&
        typeof record.dynamic_texts === "object" &&
        !Array.isArray(record.dynamic_texts)
      ? record.dynamic_texts as Record<string, unknown>
      : {};

    for (const key of ["flImgStorage", "flImg"]) {
      const path = getPrivatePhotoPath(dynamicTexts[key]);
      if (path) references.add(path);
    }

    const legacyPath = getPrivatePhotoPath(record.url_foto);
    if (legacyPath) references.add(legacyPath);
  }

  return references;
}

export function isOldUnreferencedPhoto(
  createdAt: unknown,
  isReferenced: boolean,
  nowMs: number,
  retentionDays = 90,
): boolean {
  if (isReferenced || typeof createdAt !== "string" || !Number.isFinite(nowMs)) {
    return false;
  }
  if (!Number.isInteger(retentionDays) || retentionDays < 30 || retentionDays > 365) {
    return false;
  }
  const timestamp = Date.parse(createdAt);
  if (!Number.isFinite(timestamp) || timestamp > nowMs) return false;
  return nowMs - timestamp >= retentionDays * 24 * 60 * 60 * 1000;
}
