/* =====================================================================
   SUPPLY CHAIN MANAGEMENT SYSTEM  v3  -  MySQL 8.0.16+
   Run:  mysql -u root -p < supply_chain_mysql_v2.sql

   WARNING: this is a DEVELOPMENT RESET CODE. It DROPS the entire
   supply_chain_db database before recreating it. Back up anything important.
   Comment out DROP DATABASE after the first successful setup if you need
   to preserve your data.
   ===================================================================== */

/* ---------------------------------------------------------------------
   1. REQUIREMENT ANALYSIS
   R1. Every product belongs to one category and one primary supplier.
   R2. Stock is held per (warehouse, product) and can never go negative.
   R3. Customers place orders; each order has one or more line items.
   R4. Placing an order deducts stock; cancelling restores it. Order
       lines are historical records: they can never be edited or deleted.
   R5. Purchase orders contain only products of the PO's supplier. Marking
       one 'Received' adds its items to the warehouse (full receipt only;
       partial receiving is out of scope).
   R6. Order lifecycle: Pending -> Shipped -> Delivered, or Pending ->
       Cancelled. A Pending order has no shipment; Shipped requires a
       shipment; Delivered requires a completed delivery record.
   R7. Every stock change (incl. brand-new stock rows) is audit-logged with
       its movement type. Warehouse transfers are recorded separately.
   R8. Business history is never physically deleted (no cascading deletes).
   --------------------------------------------------------------------- */

/* ---------------------------------------------------------------------
   2. ER DIAGRAM (text form - generate the visual one in MySQL Workbench:
      Database -> Reverse Engineer, after running section 3)
     categories 1--N products          suppliers 1--N products
     suppliers 1--N purchase_orders    warehouses 1--N purchase_orders
     purchase_orders 1--N purchase_order_items N--1 products
     warehouses N--M products (via inventory)
     customers 1--N orders             orders 1--N order_items
     order_items N--1 inventory(warehouse, product)
     orders 1--0..1 shipments N--1 carriers
     products + warehouses --- stock_transfers (from / to)
     inventory --- stock_audit (history)
   --------------------------------------------------------------------- */

CREATE DATABASE supply_chain_db;
USE supply_chain_db;

/* ---------------------------------------------------------------------
   3-5. TABLES, KEYS, CONSTRAINTS   (14 tables)
   --------------------------------------------------------------------- */
CREATE TABLE categories (
    category_id   INT AUTO_INCREMENT PRIMARY KEY,
    category_name VARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE suppliers (
    supplier_id   INT AUTO_INCREMENT PRIMARY KEY,
    supplier_name VARCHAR(100) NOT NULL,
    email         VARCHAR(100) NOT NULL UNIQUE,
    phone         VARCHAR(15),
    city          VARCHAR(50)  NOT NULL,
    rating        TINYINT NOT NULL DEFAULT 3,
    status        ENUM('Active','Inactive') NOT NULL DEFAULT 'Active',
    created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT chk_supplier_rating CHECK (rating BETWEEN 1 AND 5)
);

CREATE TABLE products (
    product_id    INT AUTO_INCREMENT PRIMARY KEY,
    sku           VARCHAR(20)  NOT NULL UNIQUE,
    product_name  VARCHAR(100) NOT NULL,
    category_id   INT NOT NULL,
    supplier_id   INT NOT NULL,
    unit_price    DECIMAL(10,2) NOT NULL,
    reorder_level INT NOT NULL DEFAULT 10,
    CONSTRAINT chk_product_price   CHECK (unit_price > 0),
    CONSTRAINT chk_reorder_level   CHECK (reorder_level >= 0),
    CONSTRAINT fk_product_category FOREIGN KEY (category_id) REFERENCES categories(category_id),
    CONSTRAINT fk_product_supplier FOREIGN KEY (supplier_id) REFERENCES suppliers(supplier_id)
);

CREATE TABLE warehouses (
    warehouse_id   INT AUTO_INCREMENT PRIMARY KEY,
    warehouse_name VARCHAR(100) NOT NULL,
    city           VARCHAR(50)  NOT NULL,
    capacity       INT NOT NULL,
    CONSTRAINT chk_wh_capacity CHECK (capacity > 0)
);

CREATE TABLE inventory (
    warehouse_id INT NOT NULL,
    product_id   INT NOT NULL,
    quantity     INT NOT NULL DEFAULT 0,
    PRIMARY KEY (warehouse_id, product_id),
    CONSTRAINT chk_inv_qty CHECK (quantity >= 0),
    CONSTRAINT fk_inv_wh   FOREIGN KEY (warehouse_id) REFERENCES warehouses(warehouse_id),
    CONSTRAINT fk_inv_prod FOREIGN KEY (product_id)   REFERENCES products(product_id)
);

CREATE TABLE customers (
    customer_id   INT AUTO_INCREMENT PRIMARY KEY,
    customer_name VARCHAR(100) NOT NULL,
    email         VARCHAR(100) NOT NULL UNIQUE,
    city          VARCHAR(50)
);

CREATE TABLE orders (
    order_id     INT AUTO_INCREMENT PRIMARY KEY,
    customer_id  INT NOT NULL,
    order_date   DATE NOT NULL DEFAULT (CURRENT_DATE),
    status       ENUM('Pending','Shipped','Delivered','Cancelled') NOT NULL DEFAULT 'Pending',
    total_amount DECIMAL(12,2) NOT NULL DEFAULT 0,
    CONSTRAINT fk_order_customer FOREIGN KEY (customer_id) REFERENCES customers(customer_id)
);

CREATE TABLE order_items (
    order_item_id INT AUTO_INCREMENT PRIMARY KEY,
    order_id      INT NOT NULL,
    product_id    INT NOT NULL,
    warehouse_id  INT NOT NULL,
    quantity      INT NOT NULL,
    unit_price    DECIMAL(10,2) NOT NULL DEFAULT 0,   -- 0 => trigger copies product price
    CONSTRAINT chk_oi_qty   CHECK (quantity > 0),
    CONSTRAINT chk_oi_price CHECK (unit_price > 0),
    CONSTRAINT fk_oi_order FOREIGN KEY (order_id) REFERENCES orders(order_id) ON DELETE RESTRICT,
    CONSTRAINT fk_oi_inv   FOREIGN KEY (warehouse_id, product_id) REFERENCES inventory(warehouse_id, product_id)
);

CREATE TABLE purchase_orders (
    po_id         INT AUTO_INCREMENT PRIMARY KEY,
    supplier_id   INT NOT NULL,
    warehouse_id  INT NOT NULL,
    po_date       DATE NOT NULL DEFAULT (CURRENT_DATE),
    expected_date DATE,
    status        ENUM('Placed','Received','Cancelled') NOT NULL DEFAULT 'Placed',
    CONSTRAINT fk_po_supplier  FOREIGN KEY (supplier_id)  REFERENCES suppliers(supplier_id),
    CONSTRAINT fk_po_warehouse FOREIGN KEY (warehouse_id) REFERENCES warehouses(warehouse_id)
);

CREATE TABLE purchase_order_items (
    po_item_id INT AUTO_INCREMENT PRIMARY KEY,
    po_id      INT NOT NULL,
    product_id INT NOT NULL,
    quantity   INT NOT NULL,
    unit_cost  DECIMAL(10,2) NOT NULL,
    CONSTRAINT chk_poi_qty  CHECK (quantity > 0),
    CONSTRAINT chk_poi_cost CHECK (unit_cost > 0),
    CONSTRAINT fk_poi_po   FOREIGN KEY (po_id)      REFERENCES purchase_orders(po_id) ON DELETE RESTRICT,
    CONSTRAINT fk_poi_prod FOREIGN KEY (product_id) REFERENCES products(product_id)
);

CREATE TABLE carriers (
    carrier_id   INT AUTO_INCREMENT PRIMARY KEY,
    carrier_name VARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE shipments (
    shipment_id   INT AUTO_INCREMENT PRIMARY KEY,
    order_id      INT NOT NULL,
    carrier_id    INT NOT NULL,
    shipped_date  DATE,
    delivery_date DATE,
    status        ENUM('In Transit','Delivered','Delayed') NOT NULL DEFAULT 'In Transit',
    CONSTRAINT chk_ship_dates CHECK (
        delivery_date IS NULL OR (shipped_date IS NOT NULL AND delivery_date >= shipped_date)),
    CONSTRAINT chk_ship_delivered CHECK (status <> 'Delivered' OR delivery_date IS NOT NULL),
    CONSTRAINT uq_shipment_order UNIQUE (order_id),
    CONSTRAINT fk_ship_order   FOREIGN KEY (order_id)   REFERENCES orders(order_id),
    CONSTRAINT fk_ship_carrier FOREIGN KEY (carrier_id) REFERENCES carriers(carrier_id)
);

CREATE TABLE stock_audit (
    audit_id      INT AUTO_INCREMENT PRIMARY KEY,
    warehouse_id  INT NOT NULL,
    product_id    INT NOT NULL,
    old_qty       INT NOT NULL,
    new_qty       INT NOT NULL,
    movement_type VARCHAR(30) NOT NULL,
    changed_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE stock_transfers (
    transfer_id       INT AUTO_INCREMENT PRIMARY KEY,
    product_id        INT NOT NULL,
    from_warehouse_id INT NOT NULL,
    to_warehouse_id   INT NOT NULL,
    quantity          INT NOT NULL,
    transferred_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT chk_tr_qty  CHECK (quantity > 0),
    CONSTRAINT chk_tr_diff CHECK (from_warehouse_id <> to_warehouse_id),
    CONSTRAINT fk_tr_prod FOREIGN KEY (product_id)        REFERENCES products(product_id),
    CONSTRAINT fk_tr_from FOREIGN KEY (from_warehouse_id) REFERENCES warehouses(warehouse_id),
    CONSTRAINT fk_tr_to   FOREIGN KEY (to_warehouse_id)   REFERENCES warehouses(warehouse_id)
);

/* ---------------------------------------------------------------------
   11. TRIGGERS  (created before data so seed data goes through the rules)
   Audit convention: inventory-changing routines set @movement_type before
   the write and reset it afterwards. The procedure error handlers also reset
   it. Session variables are a labeling convention, not a security boundary.
   --------------------------------------------------------------------- */
DELIMITER $$

-- Audit: new inventory rows
CREATE TRIGGER trg_inventory_ai AFTER INSERT ON inventory
FOR EACH ROW
BEGIN
    INSERT INTO stock_audit (warehouse_id, product_id, old_qty, new_qty, movement_type)
    VALUES (NEW.warehouse_id, NEW.product_id, 0, NEW.quantity,
            COALESCE(@movement_type, 'MANUAL_INSERT'));
END$$

-- Audit: changed inventory rows
CREATE TRIGGER trg_inventory_au AFTER UPDATE ON inventory
FOR EACH ROW
BEGIN
    IF OLD.quantity <> NEW.quantity THEN
        INSERT INTO stock_audit (warehouse_id, product_id, old_qty, new_qty, movement_type)
        VALUES (NEW.warehouse_id, NEW.product_id, OLD.quantity, NEW.quantity,
                COALESCE(@movement_type, 'MANUAL_UPDATE'));
    END IF;
END$$

-- Order lines: only on Pending orders, lock stock row, validate, price
CREATE TRIGGER trg_order_items_bi BEFORE INSERT ON order_items
FOR EACH ROW
BEGIN
    DECLARE v_status VARCHAR(20) DEFAULT NULL;
    DECLARE v_stock  INT DEFAULT NULL;

    SELECT status INTO v_status FROM orders WHERE order_id = NEW.order_id FOR UPDATE;
    IF v_status IS NOT NULL AND v_status <> 'Pending' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Items can only be added to Pending orders';
    END IF;

    SELECT quantity INTO v_stock FROM inventory
    WHERE warehouse_id = NEW.warehouse_id AND product_id = NEW.product_id FOR UPDATE;
    IF v_stock IS NULL OR v_stock < NEW.quantity THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Insufficient stock in selected warehouse';
    END IF;

    IF NEW.unit_price = 0 THEN
        SET NEW.unit_price = (SELECT unit_price FROM products WHERE product_id = NEW.product_id);
    END IF;
END$$

CREATE TRIGGER trg_order_items_ai AFTER INSERT ON order_items
FOR EACH ROW
BEGIN
    SET @movement_type = 'SALE';
    UPDATE inventory SET quantity = quantity - NEW.quantity
    WHERE warehouse_id = NEW.warehouse_id AND product_id = NEW.product_id;
    SET @movement_type = NULL;

    -- Permit only this trigger-controlled update to the calculated order total.
    SET @allow_order_total_update = 1;
    UPDATE orders SET total_amount = total_amount + (NEW.quantity * NEW.unit_price)
    WHERE order_id = NEW.order_id;
    SET @allow_order_total_update = NULL;
END$$

-- Order lines are immutable history
CREATE TRIGGER trg_order_items_bu BEFORE UPDATE ON order_items
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order items cannot be modified; cancel the order instead';
END$$

CREATE TRIGGER trg_order_items_bd BEFORE DELETE ON order_items
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order items cannot be deleted; cancel the order instead';
END$$

-- Orders are never physically deleted
CREATE TRIGGER trg_orders_bd BEFORE DELETE ON orders
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Orders cannot be deleted; cancel the order instead';
END$$

-- Order lifecycle rules (R6)
CREATE TRIGGER trg_orders_bu BEFORE UPDATE ON orders
FOR EACH ROW
BEGIN
    -- Customer and order date are historical facts; never rewrite them.
    IF NOT (NEW.customer_id <=> OLD.customer_id)
       OR NOT (NEW.order_date <=> OLD.order_date) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order customer and date are immutable';
    END IF;

    -- total_amount is derived from order_items and may only be changed by its trigger.
    IF NOT (NEW.total_amount <=> OLD.total_amount)
       AND COALESCE(@allow_order_total_update, 0) <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order total is calculated from order items';
    END IF;

    IF NEW.status <> OLD.status THEN
        IF NOT ((OLD.status = 'Pending' AND NEW.status IN ('Shipped','Cancelled'))
             OR (OLD.status = 'Shipped' AND NEW.status = 'Delivered')) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid order status transition';
        END IF;
        IF NEW.status = 'Shipped' AND NOT EXISTS
           (SELECT 1 FROM shipments WHERE order_id = NEW.order_id) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot ship an order without a shipment record';
        END IF;
        IF NEW.status = 'Delivered' AND NOT EXISTS
           (SELECT 1 FROM shipments WHERE order_id = NEW.order_id AND status = 'Delivered') THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot deliver an order without a completed delivery record';
        END IF;
    END IF;
END$$

-- Cancellation restores stock, no matter how the status was changed
CREATE TRIGGER trg_orders_au AFTER UPDATE ON orders
FOR EACH ROW
BEGIN
    IF NEW.status = 'Cancelled' AND OLD.status <> 'Cancelled' THEN
        SET @movement_type = 'ORDER_CANCEL';
        UPDATE inventory i
        JOIN (SELECT warehouse_id, product_id, SUM(quantity) AS q
              FROM order_items WHERE order_id = NEW.order_id
              GROUP BY warehouse_id, product_id) t
          ON t.warehouse_id = i.warehouse_id AND t.product_id = i.product_id
        SET i.quantity = i.quantity + t.q;
        SET @movement_type = NULL;
    END IF;
END$$

-- Purchase order items: supplier must match and the PO must be open.
CREATE TRIGGER trg_poi_bi BEFORE INSERT ON purchase_order_items
FOR EACH ROW
BEGIN
    DECLARE v_po_supplier   INT DEFAULT NULL;
    DECLARE v_prod_supplier INT DEFAULT NULL;
    DECLARE v_status        VARCHAR(20) DEFAULT NULL;

    SELECT supplier_id, status INTO v_po_supplier, v_status
    FROM purchase_orders WHERE po_id = NEW.po_id FOR UPDATE;
    SELECT supplier_id INTO v_prod_supplier
    FROM products WHERE product_id = NEW.product_id;

    IF v_status IS NULL OR v_status <> 'Placed' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Items can only be added to Placed purchase orders';
    END IF;
    IF v_po_supplier <> v_prod_supplier THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Product does not belong to the purchase order supplier';
    END IF;
END$$

CREATE TRIGGER trg_poi_bu BEFORE UPDATE ON purchase_order_items
FOR EACH ROW
BEGIN
    DECLARE v_po_supplier   INT DEFAULT NULL;
    DECLARE v_prod_supplier INT DEFAULT NULL;
    DECLARE v_status        VARCHAR(20) DEFAULT NULL;

    SELECT supplier_id, status INTO v_po_supplier, v_status
    FROM purchase_orders WHERE po_id = NEW.po_id FOR UPDATE;
    SELECT supplier_id INTO v_prod_supplier
    FROM products WHERE product_id = NEW.product_id;

    IF v_status IS NULL OR v_status <> 'Placed' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Items of a closed purchase order cannot be modified';
    END IF;
    IF v_po_supplier <> v_prod_supplier THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Product does not belong to the purchase order supplier';
    END IF;
END$$

CREATE TRIGGER trg_poi_bd BEFORE DELETE ON purchase_order_items
FOR EACH ROW
BEGIN
    DECLARE v_status VARCHAR(20) DEFAULT NULL;
    SELECT status INTO v_status
    FROM purchase_orders WHERE po_id = OLD.po_id FOR UPDATE;

    IF v_status IS NULL OR v_status <> 'Placed' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Items of a closed purchase order cannot be deleted';
    END IF;
END$$

-- Purchase order status rules
CREATE TRIGGER trg_po_bu BEFORE UPDATE ON purchase_orders
FOR EACH ROW
BEGIN
    IF NOT (NEW.supplier_id <=> OLD.supplier_id)
       OR NOT (NEW.warehouse_id <=> OLD.warehouse_id)
       OR NOT (NEW.po_date <=> OLD.po_date)
       OR NOT (NEW.expected_date <=> OLD.expected_date) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Purchase order header details are immutable';
    END IF;

    IF NEW.status <> OLD.status THEN
        IF OLD.status <> 'Placed' OR NEW.status NOT IN ('Received','Cancelled') THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid purchase order status transition';
        END IF;
        IF NEW.status = 'Received' AND NOT EXISTS
           (SELECT 1 FROM purchase_order_items WHERE po_id = NEW.po_id) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot receive an empty purchase order';
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_po_au AFTER UPDATE ON purchase_orders
FOR EACH ROW
BEGIN
    IF NEW.status = 'Received' AND OLD.status <> 'Received' THEN
        SET @movement_type = 'PURCHASE_RECEIPT';
        INSERT INTO inventory (warehouse_id, product_id, quantity)
        SELECT NEW.warehouse_id, product_id, SUM(quantity)
        FROM purchase_order_items WHERE po_id = NEW.po_id GROUP BY product_id
        ON DUPLICATE KEY UPDATE quantity = inventory.quantity + VALUES(quantity);
        SET @movement_type = NULL;
    END IF;
END$$

-- Shipment rows are created only for Pending orders and are then lifecycle-controlled.
CREATE TRIGGER trg_shipments_bi BEFORE INSERT ON shipments
FOR EACH ROW
BEGIN
    DECLARE v_order_status VARCHAR(20) DEFAULT NULL;
    SELECT status INTO v_order_status
    FROM orders WHERE order_id = NEW.order_id FOR UPDATE;

    IF COALESCE(@allow_shipment_insert, 0) <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Create shipments through sp_ship_order';
    END IF;
    IF v_order_status IS NULL OR v_order_status <> 'Pending' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A shipment can only be created for a Pending order';
    END IF;
    IF NEW.shipped_date IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Shipment date is required';
    END IF;
    IF NEW.status = 'Delivered' AND NEW.delivery_date IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Delivered shipment requires a delivery date';
    END IF;
END$$

CREATE TRIGGER trg_shipments_bu BEFORE UPDATE ON shipments
FOR EACH ROW
BEGIN
    DECLARE v_order_status VARCHAR(20) DEFAULT NULL;

    IF COALESCE(@allow_shipment_update, 0) <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Update shipment status through a stored procedure';
    END IF;

    IF NEW.order_id <> OLD.order_id
       OR NEW.carrier_id <> OLD.carrier_id
       OR NOT (NEW.shipped_date <=> OLD.shipped_date) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Shipment identity and shipped date are immutable';
    END IF;

    SELECT status INTO v_order_status
    FROM orders WHERE order_id = OLD.order_id FOR UPDATE;

    IF v_order_status IS NULL OR v_order_status <> 'Shipped' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Shipment updates require a Shipped order';
    END IF;
    IF OLD.status = 'Delivered' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Delivered shipments are immutable';
    END IF;
    IF NEW.status NOT IN ('In Transit','Delayed','Delivered') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid shipment status';
    END IF;
    IF NEW.status = 'Delivered' AND NEW.delivery_date IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Delivered shipment requires a delivery date';
    END IF;
    IF NEW.status <> 'Delivered' AND NEW.delivery_date IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only Delivered shipments may have a delivery date';
    END IF;
END$$

CREATE TRIGGER trg_shipments_bd BEFORE DELETE ON shipments
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Shipment history cannot be deleted';
END$$

CREATE TRIGGER trg_po_bd BEFORE DELETE ON purchase_orders
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Purchase order history cannot be deleted';
END$$

CREATE TRIGGER trg_stock_audit_bu BEFORE UPDATE ON stock_audit
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Stock audit history is immutable';
END$$

CREATE TRIGGER trg_stock_audit_bd BEFORE DELETE ON stock_audit
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Stock audit history cannot be deleted';
END$$

CREATE TRIGGER trg_stock_transfers_bi BEFORE INSERT ON stock_transfers
FOR EACH ROW
BEGIN
    IF COALESCE(@allow_transfer_insert, 0) <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Create stock transfers through sp_transfer_stock';
    END IF;
END$$

CREATE TRIGGER trg_stock_transfers_bu BEFORE UPDATE ON stock_transfers
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Stock transfer history is immutable';
END$$

CREATE TRIGGER trg_stock_transfers_bd BEFORE DELETE ON stock_transfers
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Stock transfer history cannot be deleted';
END$$

/* ---------------------------------------------------------------------
   9. VIEWS
   --------------------------------------------------------------------- */
CREATE VIEW v_stock_overview AS
SELECT w.warehouse_name, p.sku, p.product_name, i.quantity, p.reorder_level,
       CASE WHEN i.quantity <= p.reorder_level THEN 'REORDER' ELSE 'OK' END AS stock_status
FROM inventory i
JOIN warehouses w ON w.warehouse_id = i.warehouse_id
JOIN products   p ON p.product_id   = i.product_id;

CREATE VIEW v_low_stock AS
SELECT * FROM v_stock_overview WHERE stock_status = 'REORDER';

CREATE VIEW v_order_summary AS
SELECT o.order_id, c.customer_name, o.order_date, o.status,
       COUNT(oi.order_item_id) AS line_items, o.total_amount
FROM orders o
JOIN customers c         ON c.customer_id = o.customer_id
LEFT JOIN order_items oi ON oi.order_id   = o.order_id
GROUP BY o.order_id, c.customer_name, o.order_date, o.status, o.total_amount;

CREATE VIEW v_supplier_performance AS
SELECT s.supplier_id, s.supplier_name, s.rating,
       COUNT(po.po_id) AS total_pos,
       COALESCE(SUM(po.status = 'Received'), 0) AS received_pos
FROM suppliers s
LEFT JOIN purchase_orders po ON po.supplier_id = s.supplier_id
GROUP BY s.supplier_id, s.supplier_name, s.rating;

DELIMITER ;

/* ---------------------------------------------------------------------
   10. STORED PROCEDURES  (12. TRANSACTIONS live inside them)
   --------------------------------------------------------------------- */
-- Intermediate scope: this procedure creates one order line per call.
DELIMITER $$
CREATE PROCEDURE sp_place_order(
    IN p_customer_id INT, IN p_product_id INT, IN p_warehouse_id INT,
    IN p_qty INT, OUT p_order_id INT)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN ROLLBACK; SET @movement_type = NULL; SET @allow_order_total_update = NULL; RESIGNAL; END;

    IF p_qty IS NULL OR p_qty <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Quantity must be positive';
    END IF;

    START TRANSACTION;
        INSERT INTO orders (customer_id) VALUES (p_customer_id);
        SET p_order_id = LAST_INSERT_ID();
        -- trigger locks the stock row (FOR UPDATE), validates, prices, deducts
        INSERT INTO order_items (order_id, product_id, warehouse_id, quantity)
        VALUES (p_order_id, p_product_id, p_warehouse_id, p_qty);
    COMMIT;
END$$

CREATE PROCEDURE sp_cancel_order(IN p_order_id INT)
BEGIN
    DECLARE v_status VARCHAR(20) DEFAULT NULL;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN ROLLBACK; SET @movement_type = NULL; SET @allow_order_total_update = NULL; RESIGNAL; END;

    START TRANSACTION;
        SELECT status INTO v_status FROM orders WHERE order_id = p_order_id FOR UPDATE;
        IF v_status IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order not found';
        END IF;
        IF v_status <> 'Pending' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only Pending orders can be cancelled';
        END IF;
        UPDATE orders SET status = 'Cancelled' WHERE order_id = p_order_id;  -- trigger restores stock
    COMMIT;
END$$

CREATE PROCEDURE sp_ship_order(IN p_order_id INT, IN p_carrier_id INT)
BEGIN
    DECLARE v_status VARCHAR(20) DEFAULT NULL;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @allow_shipment_insert = NULL;
        RESIGNAL;
    END;

    START TRANSACTION;
        SELECT status INTO v_status FROM orders WHERE order_id = p_order_id FOR UPDATE;
        IF v_status IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order not found';
        END IF;
        IF v_status <> 'Pending' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only Pending orders can be shipped';
        END IF;
        IF NOT EXISTS (SELECT 1 FROM order_items WHERE order_id = p_order_id) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot ship an empty order';
        END IF;
        SET @allow_shipment_insert = 1;
        INSERT INTO shipments (order_id, carrier_id, shipped_date)
        VALUES (p_order_id, p_carrier_id, CURRENT_DATE);
        SET @allow_shipment_insert = NULL;
        UPDATE orders SET status = 'Shipped' WHERE order_id = p_order_id;
    COMMIT;
END$$

CREATE PROCEDURE sp_deliver_order(IN p_order_id INT)
BEGIN
    DECLARE v_status VARCHAR(20) DEFAULT NULL;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @allow_shipment_update = NULL;
        RESIGNAL;
    END;

    START TRANSACTION;
        SELECT status INTO v_status FROM orders WHERE order_id = p_order_id FOR UPDATE;
        IF v_status IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Order not found';
        END IF;
        IF v_status <> 'Shipped' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only Shipped orders can be delivered';
        END IF;
        SET @allow_shipment_update = 1;
        UPDATE shipments SET status = 'Delivered', delivery_date = CURRENT_DATE
        WHERE order_id = p_order_id;
        SET @allow_shipment_update = NULL;
        UPDATE orders SET status = 'Delivered' WHERE order_id = p_order_id;
    COMMIT;
END$$

CREATE PROCEDURE sp_mark_shipment_delayed(IN p_order_id INT)
BEGIN
    DECLARE v_status VARCHAR(20) DEFAULT NULL;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @allow_shipment_update = NULL;
        RESIGNAL;
    END;

    START TRANSACTION;
        SELECT status INTO v_status
        FROM orders WHERE order_id = p_order_id FOR UPDATE;
        IF v_status IS NULL OR v_status <> 'Shipped' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only a Shipped order can be marked Delayed';
        END IF;
        SET @allow_shipment_update = 1;
        UPDATE shipments SET status = 'Delayed'
        WHERE order_id = p_order_id;
        SET @allow_shipment_update = NULL;
    COMMIT;
END$$

CREATE PROCEDURE sp_receive_po(IN p_po_id INT)
BEGIN
    DECLARE v_status VARCHAR(20) DEFAULT NULL;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN ROLLBACK; SET @movement_type = NULL; SET @allow_order_total_update = NULL; RESIGNAL; END;

    START TRANSACTION;
        SELECT status INTO v_status FROM purchase_orders WHERE po_id = p_po_id FOR UPDATE;
        IF v_status IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Purchase order not found';
        END IF;
        IF v_status <> 'Placed' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Purchase order is not in Placed status';
        END IF;
        UPDATE purchase_orders SET status = 'Received' WHERE po_id = p_po_id;  -- triggers add stock
    COMMIT;
END$$

CREATE PROCEDURE sp_transfer_stock(
    IN p_product_id INT, IN p_from_wh INT, IN p_to_wh INT, IN p_qty INT)
BEGIN
    DECLARE v_src INT DEFAULT NULL;
    DECLARE v_lock_id INT DEFAULT NULL;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET @movement_type = NULL;
        SET @allow_transfer_insert = NULL;
        RESIGNAL;
    END;

    IF p_qty IS NULL OR p_qty <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Transfer quantity must be positive';
    END IF;
    IF p_from_wh = p_to_wh THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Source and destination must differ';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM warehouses WHERE warehouse_id = p_from_wh) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Source warehouse not found';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM warehouses WHERE warehouse_id = p_to_wh) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Destination warehouse not found';
    END IF;

    START TRANSACTION;
        -- Lock warehouse parent rows in ascending ID order to reduce reverse-transfer deadlocks.
        SELECT warehouse_id INTO v_lock_id
        FROM warehouses WHERE warehouse_id = LEAST(p_from_wh, p_to_wh) FOR UPDATE;
        SELECT warehouse_id INTO v_lock_id
        FROM warehouses WHERE warehouse_id = GREATEST(p_from_wh, p_to_wh) FOR UPDATE;

        SELECT quantity INTO v_src FROM inventory
        WHERE warehouse_id = p_from_wh AND product_id = p_product_id FOR UPDATE;
        IF v_src IS NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No stock record at source warehouse';
        END IF;
        IF v_src < p_qty THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Insufficient stock at source warehouse';
        END IF;

        SET @movement_type = 'TRANSFER_OUT';
        UPDATE inventory SET quantity = quantity - p_qty
        WHERE warehouse_id = p_from_wh AND product_id = p_product_id;

        SET @movement_type = 'TRANSFER_IN';
        INSERT INTO inventory (warehouse_id, product_id, quantity)
        VALUES (p_to_wh, p_product_id, p_qty) AS incoming
        ON DUPLICATE KEY UPDATE quantity = inventory.quantity + incoming.quantity;
        SET @movement_type = NULL;

        SET @allow_transfer_insert = 1;
        INSERT INTO stock_transfers (product_id, from_warehouse_id, to_warehouse_id, quantity)
        VALUES (p_product_id, p_from_wh, p_to_wh, p_qty);
        SET @allow_transfer_insert = NULL;
    COMMIT;
END$$

CREATE PROCEDURE sp_reorder_report()
BEGIN
    SELECT v.warehouse_name, v.product_name, v.quantity, v.reorder_level, s.supplier_name
    FROM v_low_stock v
    JOIN products  p ON p.sku = v.sku
    JOIN suppliers s ON s.supplier_id = p.supplier_id
    ORDER BY v.quantity;
END$$

DELIMITER ;

/* ---------------------------------------------------------------------
   6. INSERT, UPDATE, DELETE
   --------------------------------------------------------------------- */
INSERT INTO categories (category_name) VALUES
 ('Electronics'), ('Grocery'), ('Apparel'), ('Industrial Tools');

INSERT INTO suppliers (supplier_name, email, phone, city, rating) VALUES
 ('TechSource Pvt Ltd',  'sales@techsource.in',  '9876500001', 'Hyderabad',  5),
 ('FreshFarm Traders',   'info@freshfarm.in',    '9876500002', 'Vijayawada', 4),
 ('StyleWeave Textiles', 'orders@styleweave.in', '9876500003', 'Chennai',    3),
 ('IronWorks Industries','contact@ironworks.in', '9876500004', 'Pune',       4);

INSERT INTO products (sku, product_name, category_id, supplier_id, unit_price, reorder_level) VALUES
 ('ELE-001', 'Wireless Mouse',      1, 1,  599.00, 20),
 ('ELE-002', 'Mechanical Keyboard', 1, 1, 2499.00, 15),
 ('GRO-001', 'Basmati Rice 25kg',   2, 2, 1800.00, 30),
 ('GRO-002', 'Cold Pressed Oil 5L', 2, 2, 1200.00, 25),
 ('APP-001', 'Cotton T-Shirt',      3, 3,  349.00, 40),
 ('IND-001', 'Cordless Drill',      4, 4, 3999.00, 10);

INSERT INTO warehouses (warehouse_name, city, capacity) VALUES
 ('Hyderabad Central Hub', 'Hyderabad', 50000),
 ('Chennai Distribution',  'Chennai',   30000),
 ('Pune Depot',            'Pune',      20000);

SET @movement_type = 'OPENING_STOCK';
INSERT INTO inventory (warehouse_id, product_id, quantity) VALUES
 (1,1,100),(1,2,40),(1,3,200),(1,5,150),
 (2,1,60),(2,4,120),(2,5,15),
 (3,6,25),(3,2,8);
SET @movement_type = NULL;

INSERT INTO customers (customer_name, email, city) VALUES
 ('Ravi Kumar',   'ravi@example.com',  'Hyderabad'),
 ('Anita Sharma', 'anita@example.com', 'Chennai'),
 ('Vikram Retail','vikram@example.com','Pune'),
 ('Sneha Stores', 'sneha@example.com', 'Bengaluru');

INSERT INTO carriers (carrier_name) VALUES ('BlueDart'), ('Delhivery'), ('DTDC');

-- UPDATE
UPDATE products  SET unit_price = unit_price * 1.05 WHERE category_id = 1;
UPDATE suppliers SET rating = 5 WHERE supplier_name = 'IronWorks Industries';
UPDATE customers SET city = 'Hyderabad' WHERE customer_name = 'Sneha Stores';

-- DELETE
INSERT INTO carriers (carrier_name) VALUES ('TempCourier');
DELETE FROM carriers WHERE carrier_name = 'TempCourier';

/* ---------------------------------------------------------------------
   Sample transactional data (everything goes through procedures)
   --------------------------------------------------------------------- */
CALL sp_place_order(1, 1, 1,  5, @o1);   -- Ravi: 5 mice
CALL sp_place_order(2, 4, 2, 10, @o2);   -- Anita: 10 oil cans
CALL sp_place_order(3, 6, 3,  4, @o3);   -- Vikram: 4 drills
CALL sp_place_order(1, 5, 1, 20, @o4);   -- Ravi: 20 t-shirts (stays Pending)
CALL sp_place_order(4, 2, 1,  6, @o5);   -- Sneha: 6 keyboards...
CALL sp_cancel_order(@o5);               -- ...cancelled: stock restored

INSERT INTO purchase_orders (supplier_id, warehouse_id, expected_date) VALUES
 (1, 3, DATE_ADD(CURRENT_DATE, INTERVAL 7 DAY)),
 (2, 2, DATE_ADD(CURRENT_DATE, INTERVAL 5 DAY));
INSERT INTO purchase_order_items (po_id, product_id, quantity, unit_cost) VALUES
 (1, 2, 50, 2000.00),
 (2, 3, 100, 1500.00);
CALL sp_receive_po(1);         
          -- +50 keyboards in Pune

CALL sp_ship_order(1, 1);
CALL sp_ship_order(2, 2);
CALL sp_ship_order(3, 1);
CALL sp_mark_shipment_delayed(3);
CALL sp_deliver_order(1);

CALL sp_transfer_stock(1, 1, 3, 10);     -- 10 mice Hyderabad -> Pune (Pune has none: row is created)

/* ---------------------------------------------------------------------
   7. SELECT QUERIES
   --------------------------------------------------------------------- */
SELECT sku, product_name, unit_price FROM products WHERE unit_price > 1000 ORDER BY unit_price DESC;

SELECT * FROM suppliers WHERE supplier_name LIKE '%Traders%' OR city IN ('Pune','Chennai');

SELECT p.product_name, SUM(i.quantity) AS total_stock
FROM inventory i JOIN products p ON p.product_id = i.product_id
GROUP BY p.product_id, p.product_name
HAVING SUM(i.quantity) > 50
ORDER BY total_stock DESC;

SELECT DATE_FORMAT(order_date, '%Y-%m') AS month, COUNT(*) AS orders, SUM(total_amount) AS revenue
FROM orders WHERE status <> 'Cancelled' GROUP BY month;

SELECT product_name, unit_price FROM products ORDER BY unit_price DESC LIMIT 3;

/* ---------------------------------------------------------------------
   8. JOINS & SUBQUERIES
   --------------------------------------------------------------------- */
SELECT o.order_id, c.customer_name, p.product_name, oi.quantity, w.warehouse_name, o.status
FROM orders o
JOIN customers   c  ON c.customer_id  = o.customer_id
JOIN order_items oi ON oi.order_id    = o.order_id
JOIN products    p  ON p.product_id   = oi.product_id
JOIN warehouses  w  ON w.warehouse_id = oi.warehouse_id;

SELECT c.customer_name FROM customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id
WHERE o.order_id IS NULL;

SELECT p.product_name FROM products p
LEFT JOIN inventory i ON i.product_id = p.product_id
WHERE i.product_id IS NULL;

SELECT s.shipment_id, c.carrier_name, s.status
FROM shipments s JOIN carriers c ON c.carrier_id = s.carrier_id
WHERE s.status = 'Delayed';

SELECT product_name, unit_price FROM products
WHERE unit_price > (SELECT AVG(unit_price) FROM products);

SELECT supplier_name FROM suppliers
WHERE supplier_id IN (
    SELECT p.supplier_id FROM products p
    JOIN inventory i ON i.product_id = p.product_id
    WHERE i.quantity <= p.reorder_level);

SELECT c.customer_name,
       (SELECT MAX(o.total_amount) FROM orders o WHERE o.customer_id = c.customer_id) AS biggest_order
FROM customers c;

SELECT w.warehouse_name FROM warehouses w
WHERE EXISTS (SELECT 1 FROM order_items oi WHERE oi.warehouse_id = w.warehouse_id);

SELECT * FROM v_low_stock;
SELECT * FROM v_order_summary;
SELECT * FROM v_supplier_performance;
CALL sp_reorder_report();
SELECT * FROM stock_transfers;
SELECT * FROM stock_audit ORDER BY audit_id;


/* ---------------------------------------------------------------------
   VERSION 3 DESIGN NOTES
   - PO item INSERT/UPDATE/DELETE is restricted to Placed purchase orders.
   - Shipment creation and status updates are procedure-controlled; one shipment per order.
   - Order customer/date are immutable; total_amount is trigger-calculated.
   - Transfers lock the two warehouse parent rows in ascending ID order.
   - sp_place_order creates one line item per order (intermediate scope).
   - Orders may be created directly as Pending, but shipping an empty order
     is blocked. Use sp_place_order for normal order creation.
   --------------------------------------------------------------------- */
