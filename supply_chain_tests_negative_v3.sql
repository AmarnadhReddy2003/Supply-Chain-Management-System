/* =====================================================================
   SUPPLY CHAIN MANAGEMENT SYSTEM v3 - NEGATIVE TEST CASES

   IMPORTANT:
   - Each case below is expected to raise a SQL error.
   - Run ONE CASE AT A TIME. Do not execute this whole file as a batch:
     many SQL clients stop at the first expected error.
   - The main setup script does NOT reset or drop an existing database.
   - For a pristine baseline, first ensure that you do not need the current
     project data. Then manually drop the existing supply_chain_db database
     and run supply_chain_mysql_v3.sql once to recreate the baseline.
   - Run the setup statements inside a case immediately before its
     failing statement, in the same MySQL session.
   - N11: after the expected duplicate-key error, manually execute
     SET @allow_shipment_insert = NULL; in the SAME MySQL session.
   ===================================================================== */
USE supply_chain_db;

/* N1. Oversell: should fail with insufficient stock.
CALL sp_place_order(1, 6, 3, 9999, @new_order_id);
*/

/* N2. Edit an existing order line: immutable history.
UPDATE order_items SET quantity = 8 WHERE order_id = 4;
*/

/* N3. Delete an order line: immutable history.
DELETE FROM order_items WHERE order_id = 4;
*/

/* N4. Delete an order: business history is retained.
DELETE FROM orders WHERE order_id = 4;
*/

/* N5. Cancel an already-shipped order.
CALL sp_cancel_order(2);
*/

/* N6. Skip the lifecycle and move Pending directly to Delivered.
UPDATE orders SET status = 'Delivered' WHERE order_id = 4;
*/

/* N7. Change the calculated order total directly.
UPDATE orders SET total_amount = 1.00 WHERE order_id = 4;
*/

/* N8. Change a received purchase-order line.
UPDATE purchase_order_items
SET quantity = quantity + 1
WHERE po_id = 1;
*/

/* N9. Delete a received purchase-order line.
DELETE FROM purchase_order_items WHERE po_id = 1;
*/

/* N10. Insert a shipment directly, bypassing sp_ship_order.
INSERT INTO shipments (order_id, carrier_id, shipped_date)
VALUES (4, 1, CURRENT_DATE);
*/

/* N11. Verify the UNIQUE(order_id) rule rejects a second shipment.
-- The test-only session variable permits the first insert so the second
-- insert reaches the UNIQUE constraint. Run this case after restoring
-- the seeded baseline. Execute the statements sequentially in one session.
INSERT INTO orders (customer_id) VALUES (1);
SET @shipment_test_order = LAST_INSERT_ID();
SET @allow_shipment_insert = 1;
INSERT INTO shipments (order_id, carrier_id, shipped_date)
VALUES (@shipment_test_order, 1, CURRENT_DATE);
-- This second insert for the same order must fail with a duplicate-key error.
INSERT INTO shipments (order_id, carrier_id, shipped_date)
VALUES (@shipment_test_order, 2, CURRENT_DATE);
-- After the expected error, run this manually in the same session:
-- SET @allow_shipment_insert = NULL;
*/

/* N12. Change a delivered shipment.
UPDATE shipments
SET status = 'Delayed', delivery_date = NULL
WHERE order_id = 1;
*/

/* N13. Transfer stock from a warehouse to itself.
CALL sp_transfer_stock(1, 1, 1, 1);
*/

/* N14. Transfer more stock than the source warehouse holds.
CALL sp_transfer_stock(1, 2, 1, 9999);
*/

/* N15. Transfer from a warehouse/product combination with no inventory row.
CALL sp_transfer_stock(6, 1, 2, 1);
*/

/* N16. Wrong supplier on a purchase-order line.
-- Setup creates a new Placed PO for supplier 1.
INSERT INTO purchase_orders (supplier_id, warehouse_id)
VALUES (1, 1);
SET @test_po_id = LAST_INSERT_ID();
-- Product 3 belongs to supplier 2, so this insert must fail.
INSERT INTO purchase_order_items (po_id, product_id, quantity, unit_cost)
VALUES (@test_po_id, 3, 10, 100.00);
*/

/* N17. Receive an empty purchase order.
INSERT INTO purchase_orders (supplier_id, warehouse_id)
VALUES (1, 1);
SET @empty_po_id = LAST_INSERT_ID();
CALL sp_receive_po(@empty_po_id);
*/

/* N18. Rewrite purchase-order header history.
UPDATE purchase_orders
SET warehouse_id = 2
WHERE po_id = 1;
*/

/* N19. Directly make inventory negative.
UPDATE inventory
SET quantity = -5
WHERE warehouse_id = 1 AND product_id = 1;
*/

/* N20. Negative product reorder level.
UPDATE products SET reorder_level = -1 WHERE product_id = 1;
*/

/* N21. Delete a purchase-order header.
-- A Placed PO without items is used so the FK does not mask the trigger.
INSERT INTO purchase_orders (supplier_id, warehouse_id)
VALUES (1, 1);
SET @delete_po_id = LAST_INSERT_ID();
DELETE FROM purchase_orders WHERE po_id = @delete_po_id;
*/

/* N22. Delete shipment history.
DELETE FROM shipments WHERE order_id = 1;
*/

/* N23. Rewrite the customer on an existing order.
UPDATE orders SET customer_id = 2 WHERE order_id = 4;
*/

/* N24. Delete stock audit history.
DELETE FROM stock_audit WHERE audit_id = 1;
*/

/* N25. Insert a stock-transfer history row directly instead of using procedure.
INSERT INTO stock_transfers
(product_id, from_warehouse_id, to_warehouse_id, quantity)
VALUES (1, 1, 3, 1);
*/

/* N26. Cancel the same order twice.
-- First call succeeds; second call must fail. Run these two statements
-- sequentially as one case, observing that the second call raises an error.
CALL sp_cancel_order(4);
CALL sp_cancel_order(4);
*/
