-- Make this historical migration safe when the bootstrap schema already
-- created one or both policies.
DROP POLICY IF EXISTS "orders_insert_admin" ON orders;
DROP POLICY IF EXISTS "orders_delete_admin" ON orders;

CREATE POLICY "orders_insert_admin" ON orders
  FOR INSERT TO authenticated WITH CHECK (true);

CREATE POLICY "orders_delete_admin" ON orders
  FOR DELETE TO authenticated USING (true);
