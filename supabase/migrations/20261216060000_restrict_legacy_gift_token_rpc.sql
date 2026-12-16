-- Legacy gift-token lookup is only used by the server-side gift delivery Edge Function.
REVOKE ALL ON FUNCTION public.get_gift_by_token(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_gift_by_token(text) TO service_role;
