-- ============================================================
-- CORAZONCODIGO — MIGRATION 011
-- Private customer photo storage with short-lived signed delivery URLs.
--
-- Apply after migrations 008, 009 and 010.
-- Existing public user_uploads objects are retained for backward compatibility.
-- New uploads use gift_photos_private and can never be read anonymously.
-- ============================================================

BEGIN;

INSERT INTO storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
VALUES (
  'gift_photos_private',
  'gift_photos_private',
  false,
  5242880,
  ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif']
)
ON CONFLICT (id) DO UPDATE
SET name = EXCLUDED.name,
    public = false,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS gift_photos_private_insert ON storage.objects;
DROP POLICY IF EXISTS gift_photos_private_select ON storage.objects;
DROP POLICY IF EXISTS gift_photos_private_read ON storage.objects;

-- Anonymous visitors may upload only one randomly named image object.
-- No SELECT policy is created: only the trusted Edge Function signs read URLs.
CREATE POLICY gift_photos_private_insert
  ON storage.objects FOR INSERT TO anon, authenticated
  WITH CHECK (
    bucket_id = 'gift_photos_private'
    AND name ~* '^gift_photo_[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\.(jpg|jpeg|png|webp|gif)$'
  );

COMMIT;
