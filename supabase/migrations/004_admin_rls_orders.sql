-- These legacy policies may already exist in databases where the bootstrap
-- schema ran before the migration ledger was reconciled.
DROP POLICY IF EXISTS "orders_select_admin" ON orders;
DROP POLICY IF EXISTS "orders_update_admin" ON orders;

CREATE POLICY "orders_select_admin" ON orders
  FOR SELECT TO authenticated USING (true);

CREATE POLICY "orders_update_admin" ON orders
  FOR UPDATE TO authenticated USING (true);
