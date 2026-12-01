/* ================================================================
   SUPPLY CHAIN MANAGEMENT SYSTEM v3 - POSITIVE / READ-ONLY CHECKS
   Run after supply_chain_mysql_v3.sql has completed successfully.
   These checks do not intentionally modify project data.
   ================================================================ */
USE supply_chain_db;

-- P1. Confirm the expected database object counts.
-- Expected: 14 tables, 4 views, 23 triggers, and 8 stored procedures.
SELECT
    (SELECT COUNT(*) FROM information_schema.tables
     WHERE table_schema = DATABASE() AND table_type = 'BASE TABLE') AS table_count,
    (SELECT COUNT(*) FROM information_schema.views
     WHERE table_schema = DATABASE()) AS view_count,
    (SELECT COUNT(*) FROM information_schema.triggers
     WHERE trigger_schema = DATABASE()) AS trigger_count,
    (SELECT COUNT(*) FROM information_schema.routines
     WHERE routine_schema = DATABASE() AND routine_type = 'PROCEDURE') AS procedure_count;

-- P2. Stock must never be negative.
SELECT COUNT(*) AS negative_inventory_rows
FROM inventory
WHERE quantity < 0; -- expected: 0

-- P3. Every purchase order line must match its PO supplier's primary product supplier.
SELECT COUNT(*) AS supplier_mismatch_rows
FROM purchase_order_items poi
JOIN purchase_orders po ON po.po_id = poi.po_id
JOIN products p ON p.product_id = poi.product_id
WHERE po.supplier_id <> p.supplier_id; -- expected: 0

-- P4. Stored order totals must equal the sum of their immutable line items.
SELECT o.order_id, o.total_amount,
       COALESCE(SUM(oi.quantity * oi.unit_price), 0) AS calculated_total
FROM orders o
LEFT JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY o.order_id, o.total_amount
HAVING o.total_amount <> COALESCE(SUM(oi.quantity * oi.unit_price), 0);
-- expected: no rows

-- P5. Orders in Shipped/Delivered state must have the matching shipment state.
SELECT o.order_id, o.status AS order_status, s.status AS shipment_status
FROM orders o
LEFT JOIN shipments s ON s.order_id = o.order_id
WHERE (o.status = 'Shipped' AND (s.shipment_id IS NULL OR s.status = 'Delivered'))
   OR (o.status = 'Delivered' AND (s.shipment_id IS NULL OR s.status <> 'Delivered'))
   OR (o.status IN ('Pending','Cancelled') AND s.shipment_id IS NOT NULL);
-- expected: no rows

-- P6. One shipment at most per order (also enforced by UNIQUE constraint).
SELECT order_id, COUNT(*) AS shipment_count
FROM shipments
GROUP BY order_id
HAVING COUNT(*) > 1; -- expected: no rows

-- P7. Verify the seeded mouse stock total after order sale and transfer.
SELECT SUM(quantity) AS total_mouse_stock
FROM inventory
WHERE product_id = 1; -- expected: 155

-- P8. Verify all inventory rows have at least one corresponding audit event.
SELECT i.warehouse_id, i.product_id, i.quantity
FROM inventory i
LEFT JOIN stock_audit a
  ON a.warehouse_id = i.warehouse_id
 AND a.product_id = i.product_id
GROUP BY i.warehouse_id, i.product_id, i.quantity
HAVING COUNT(a.audit_id) = 0;
-- expected: no rows

-- P9. Useful project views.
SELECT * FROM v_stock_overview ORDER BY warehouse_name, product_name;
SELECT * FROM v_low_stock ORDER BY warehouse_name, product_name;
SELECT * FROM v_order_summary ORDER BY order_id;
SELECT * FROM v_supplier_performance ORDER BY supplier_id;

-- P10. Transfer and audit history.
SELECT * FROM stock_transfers ORDER BY transfer_id;
SELECT * FROM stock_audit ORDER BY audit_id;
