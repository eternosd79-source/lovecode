-- Remove Boulevard Pareja from the database catalogue when no historical order depends on it.
-- Existing orders keep their template reference so old records are never broken.
BEGIN;

DELETE FROM public.templates AS t
WHERE t.slug = 'boulevard'
  AND NOT EXISTS (
    SELECT 1
    FROM public.orders AS o
    WHERE o.template_id = t.id
  );

COMMIT;
