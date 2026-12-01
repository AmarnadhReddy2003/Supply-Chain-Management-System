# Supply Chain Management System — MySQL Version 3

## 1. Project overview

The Supply Chain Management System is an intermediate, database-focused academic project implemented in MySQL. It models the flow of products from suppliers through purchase orders and warehouse inventory to customer orders and shipments. It also records stock movements, warehouse transfers, and operational history.

The project demonstrates relational database design and SQL features including primary and foreign keys, composite keys, constraints, joins, subqueries, aggregate queries, views, triggers, stored procedures, and transactions.

**Database:** `supply_chain_db`  
**Recommended MySQL version:** MySQL 8.0.19 or later  
**Implementation:** SQL / MySQL (no application layer is included in this version)

## 2. Project files

Keep the following files together in the project repository:

| File | Purpose |
|---|---|
| `supply_chain_mysql_v3.sql` | Main schema, constraints, triggers, views, stored procedures, sample data, and demonstration queries |
| `supply_chain_tests_positive_v3.sql` | Read-only validation queries and reports |
| `supply_chain_tests_negative_v3.sql` | Negative tests designed to raise expected SQL errors |
| `supply_chain_erd_v3.md` | Mermaid ER diagram and relationship notes |

## 3. Version 3 scope and features

Version 3 includes:

- 14 relational tables covering master data, procurement, inventory, customer orders, shipping, audit history, and stock transfers.
- Primary keys, foreign keys, unique constraints, `CHECK` constraints, and enumerated status fields.
- A composite primary key on `inventory(warehouse_id, product_id)`.
- A composite foreign key from `order_items(warehouse_id, product_id)` to the inventory key.
- 23 triggers to enforce business rules and maintain stock, order totals, and audit history.
- 4 views for stock, low-stock, order, and supplier reporting.
- 8 stored procedures for order processing, shipment lifecycle, purchase receipt, stock transfer, and reorder reporting.
- Transactions and error handlers in the operational procedures.
- Positive consistency checks and negative business-rule tests.

### 3.1 Database tables

| Table | Purpose |
|---|---|
| `categories` | Product categories |
| `suppliers` | Supplier details, rating, and status |
| `products` | Product catalogue, SKU, category, primary supplier, price, and reorder level |
| `warehouses` | Warehouse details and recorded capacity |
| `inventory` | Quantity of each product at each warehouse |
| `customers` | Customer details |
| `orders` | Customer order header and lifecycle status |
| `order_items` | Product lines belonging to customer orders |
| `purchase_orders` | Purchase order header, supplier, destination warehouse, and status |
| `purchase_order_items` | Products and quantities requested on purchase orders |
| `carriers` | Shipment carrier details |
| `shipments` | Shipment and delivery status for an order |
| `stock_audit` | History of inventory quantity changes |
| `stock_transfers` | Recorded warehouse-to-warehouse stock transfers |

### 3.2 Triggers

The main SQL defines 23 triggers:

| Trigger | Purpose |
|---|---|
| `trg_inventory_ai` | Audits newly inserted inventory rows |
| `trg_inventory_au` | Audits inventory quantity changes |
| `trg_order_items_bi` | Validates pending order, stock availability, and line price |
| `trg_order_items_ai` | Deducts stock and updates the order total after an order line is inserted |
| `trg_order_items_bu` | Prevents modification of order-line history |
| `trg_order_items_bd` | Prevents deletion of order-line history |
| `trg_orders_bd` | Prevents physical deletion of orders |
| `trg_orders_bu` | Protects order history and validates order status transitions |
| `trg_orders_au` | Restores stock when an order is cancelled |
| `trg_poi_bi` | Validates purchase-order status and supplier/product match on line insertion |
| `trg_poi_bu` | Validates purchase-order status and supplier/product match on line update |
| `trg_poi_bd` | Restricts deletion of purchase-order lines after closure |
| `trg_po_bu` | Protects purchase-order header fields and validates status transitions |
| `trg_po_au` | Adds received purchase-order quantities to warehouse inventory |
| `trg_shipments_bi` | Controls shipment creation and validates its initial state |
| `trg_shipments_bu` | Controls shipment updates and delivery-state rules |
| `trg_shipments_bd` | Prevents deletion of shipment history |
| `trg_po_bd` | Prevents deletion of purchase-order history |
| `trg_stock_audit_bu` | Prevents modification of stock-audit history |
| `trg_stock_audit_bd` | Prevents deletion of stock-audit history |
| `trg_stock_transfers_bi` | Restricts direct stock-transfer history insertion |
| `trg_stock_transfers_bu` | Prevents modification of stock-transfer history |
| `trg_stock_transfers_bd` | Prevents deletion of stock-transfer history |

### 3.3 Views

| View | Purpose |
|---|---|
| `v_stock_overview` | Shows product stock by warehouse and reorder status |
| `v_low_stock` | Shows inventory rows at or below their reorder level |
| `v_order_summary` | Summarizes orders, customers, line counts, and totals |
| `v_supplier_performance` | Summarizes purchase-order counts by supplier |

### 3.4 Stored procedures

| Procedure | Purpose |
|---|---|
| `sp_place_order` | Creates an order with one order line and deducts stock |
| `sp_cancel_order` | Cancels a pending order and restores its stock |
| `sp_ship_order` | Creates a shipment and moves an order to Shipped |
| `sp_deliver_order` | Marks the shipment and order as Delivered |
| `sp_mark_shipment_delayed` | Marks a shipment as Delayed |
| `sp_receive_po` | Receives a placed purchase order and adds stock |
| `sp_transfer_stock` | Transfers stock between warehouses and records the transfer |
| `sp_reorder_report` | Reports low-stock products with supplier details |

## 4. Business workflows

### 4.1 Procurement and receiving

1. A purchase order is created for a supplier and destination warehouse.
2. Purchase-order lines are added.
3. Triggers verify that each product belongs to the purchase order's supplier.
4. The purchase order is received through `sp_receive_po`.
5. The receiving trigger adds the ordered quantities to inventory and creates stock-audit entries.

### 4.2 Customer order and fulfilment

1. `sp_place_order` creates a pending order and one order line.
2. The order-line triggers validate stock, set the product price when the supplied line price is zero, deduct inventory, and update the order total.
3. `sp_ship_order` creates the shipment and changes the order to Shipped.
4. `sp_deliver_order` completes the shipment and changes the order to Delivered.
5. A pending order can instead be cancelled through `sp_cancel_order`; the cancellation trigger restores its stock.

### 4.3 Warehouse stock transfer

1. `sp_transfer_stock` validates the source, destination, product, and quantity.
2. It locks the two warehouse records in ascending warehouse-ID order.
3. It deducts stock from the source and adds stock to the destination.
4. It records the transfer in `stock_transfers`; inventory triggers record the quantity changes in `stock_audit`.

## 5. Setup and execution

### Important setup notes

- The main SQL file creates `supply_chain_db` and then creates its objects. Run it against a clean database environment where `supply_chain_db` does not already exist.
- The current project setup script is not intended to be rerun over an existing database. It does not automatically remove an existing database. If the database already exists, do not rerun the script blindly; doing so can fail on existing objects.
- Back up any database you need to preserve before making structural changes.
- Run the main script once and confirm it completes without errors before running the test files.
- Use MySQL 8.0.19 or later. The stock-transfer procedure uses the row-alias form of `INSERT ... ON DUPLICATE KEY UPDATE`, which requires MySQL 8.0.19 or later.

### Option A — MySQL Command Line Client on Windows

1. Open MySQL Command Line Client and log in.
2. Run the main script using its full path. Replace the example path with the location of your files:

```sql
source C:/Users/YourUserName/Documents/Supply-Chain-Management-System/supply_chain_mysql_v3.sql;
```

3. After the main script completes successfully, run the positive checks:

```sql
source C:/Users/YourUserName/Documents/Supply-Chain-Management-System/supply_chain_tests_positive_v3.sql;
```

4. Run a negative test separately, following the instructions in the negative test file.

Use forward slashes in the MySQL `source` path. If the path contains spaces, the MySQL client accepts a quoted path, for example:

```sql
source "C:/Users/YourUserName/My Projects/Supply Chain/supply_chain_mysql_v3.sql";
```

### Option B — MySQL Workbench

1. Open the main `.sql` file in MySQL Workbench.
2. Connect to the intended MySQL server.
3. Execute the script.
4. Confirm that execution completes successfully and that the `supply_chain_db` schema and its objects are visible.
5. Open and execute the positive test file.
6. Execute negative test cases individually, not as one uninterrupted batch.

## 6. Testing

### Positive tests

Run `supply_chain_tests_positive_v3.sql` after the main setup script. It checks:

- Expected object counts: 14 tables, 4 views, 23 triggers, and 8 stored procedures.
- Negative inventory quantities.
- Purchase-order supplier/product mismatches.
- Stored order totals against order-line totals.
- Consistency between order and shipment statuses.
- Duplicate shipments.
- Seeded mouse stock total.
- Audit coverage for inventory rows.
- Reporting views and stock-transfer/audit history.

The seeded mouse-stock total check is based on the sample data and the sample operations in the main script. If you perform additional transactions, its expected total may change; interpret that check against the actual operations performed.

### Negative tests

The negative test file contains 26 test cases. Each is intended to produce a specific SQL error, such as insufficient stock, invalid status transitions, attempts to modify immutable history, invalid supplier/product combinations, or invalid transfers.

- Run one negative test case at a time.
- Start each case from the expected seeded baseline unless its comments specify setup statements.
- Do not run all negative tests as a single batch.
- Some negative tests intentionally change data before the failing statement. Restore the baseline before testing another case that depends on the original data.
- Test N11 uses a session variable to permit the first shipment insert so the second insert can reach the unique constraint. After the expected duplicate-key error, execute `SET @allow_shipment_insert = NULL;` in the same session.

## 7. Important design decisions and limitations

- Each product has one primary supplier in this model. Multiple suppliers per product are not represented.
- `sp_place_order` creates one order line per call. Multi-line order creation in a single procedure call is outside the current scope.
- Purchase-order receiving is full receipt only. Partial receiving is not implemented.
- `warehouses.capacity` is stored and constrained to a positive value, but capacity is not enforced against inventory volume because the project does not define product volume or a unit-of-measure model.
- `stock_audit` intentionally has no foreign keys to operational tables. Its purpose is to retain historical stock movement records independently of operational master-data relationships.
- The session variables used by triggers and procedures are internal conventions, not security boundaries. A database user with sufficient privileges can set session variables directly. Production systems should use restricted database privileges and controlled application accounts.
- This is an intermediate academic SQL project, not a production ERP or warehouse-management platform.

## 8. Suggested repository structure

```text
Supply-Chain-Management-System/
│
├── README.md
├── supply_chain_mysql_v3.sql
├── supply_chain_tests_positive_v3.sql
├── supply_chain_tests_negative_v3.sql
├── supply_chain_erd_v3.md
│
└── documentation/
    ├── Supply_Chain_Management_System PPT.pptx
    └── Supply_Chain_Management_System_Project_Report.pdf
```

## 9. Future enhancements

Possible future improvements include multi-line order creation in one procedure call, partial purchase-order receiving, capacity enforcement using product dimensions or volume, a many-to-many product/supplier relationship, role-based access control, and an application/API layer for operational users.
