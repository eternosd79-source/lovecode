-- Keep private buyer previews behind the server-side gift delivery function.
REVOKE ALL ON FUNCTION public.get_gift_preview_by_token(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_gift_preview_by_token(uuid) TO service_role;
