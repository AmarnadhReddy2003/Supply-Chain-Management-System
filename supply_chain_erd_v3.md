# Supply Chain Management System — ER Diagram (Version 3)

The diagram below represents the 14 tables and their implemented relationships in the Version 3 SQL schema.

```mermaid
erDiagram
    CATEGORIES ||--o{ PRODUCTS : classifies
    SUPPLIERS ||--o{ PRODUCTS : primary_supplier
    SUPPLIERS ||--o{ PURCHASE_ORDERS : receives_orders
    WAREHOUSES ||--o{ PURCHASE_ORDERS : destination

    PURCHASE_ORDERS ||--o{ PURCHASE_ORDER_ITEMS : contains
    PRODUCTS ||--o{ PURCHASE_ORDER_ITEMS : ordered_product

    WAREHOUSES ||--o{ INVENTORY : stores
    PRODUCTS ||--o{ INVENTORY : stocked_as

    CUSTOMERS ||--o{ ORDERS : places
    ORDERS ||--o{ ORDER_ITEMS : contains
    INVENTORY ||--o{ ORDER_ITEMS : fulfills_from

    ORDERS ||--o| SHIPMENTS : has_at_most_one_shipment
    CARRIERS ||--o{ SHIPMENTS : transports

    PRODUCTS ||--o{ STOCK_TRANSFERS : transferred_product
    WAREHOUSES ||--o{ STOCK_TRANSFERS : source_warehouse
    WAREHOUSES ||--o{ STOCK_TRANSFERS : destination_warehouse

    CATEGORIES {
        int category_id PK
        varchar category_name UK
    }

    SUPPLIERS {
        int supplier_id PK
        varchar supplier_name
        varchar email UK
        varchar phone
        varchar city
        tinyint rating
        enum status
        timestamp created_at
    }

    PRODUCTS {
        int product_id PK
        varchar sku UK
        varchar product_name
        int category_id FK
        int supplier_id FK
        decimal unit_price
        int reorder_level
    }

    WAREHOUSES {
        int warehouse_id PK
        varchar warehouse_name
        varchar city
        int capacity
    }

    INVENTORY {
        int warehouse_id PK, FK
        int product_id PK, FK
        int quantity
    }

    CUSTOMERS {
        int customer_id PK
        varchar customer_name
        varchar email UK
        varchar city
    }

    ORDERS {
        int order_id PK
        int customer_id FK
        date order_date
        enum status
        decimal total_amount
    }

    ORDER_ITEMS {
        int order_item_id PK
        int order_id FK
        int warehouse_id FK
        int product_id FK
        int quantity
        decimal unit_price
    }

    PURCHASE_ORDERS {
        int po_id PK
        int supplier_id FK
        int warehouse_id FK
        date po_date
        date expected_date
        enum status
    }

    PURCHASE_ORDER_ITEMS {
        int po_item_id PK
        int po_id FK
        int product_id FK
        int quantity
        decimal unit_cost
    }

    CARRIERS {
        int carrier_id PK
        varchar carrier_name UK
    }

    SHIPMENTS {
        int shipment_id PK
        int order_id FK, UK
        int carrier_id FK
        date shipped_date
        date delivery_date
        enum status
    }

    STOCK_AUDIT {
        int audit_id PK
        int warehouse_id
        int product_id
        int old_qty
        int new_qty
        varchar movement_type
        timestamp changed_at
    }

    STOCK_TRANSFERS {
        int transfer_id PK
        int product_id FK
        int from_warehouse_id FK
        int to_warehouse_id FK
        int quantity
        timestamp transferred_at
    }
```

## Relationship and implementation notes

- `categories` to `products` is one-to-many. Each product references one category.
- `suppliers` to `products` is one-to-many. Each product has one primary supplier in this project; multiple suppliers per product are not modelled.
- `suppliers` to `purchase_orders` is one-to-many. Each purchase order belongs to one supplier.
- `warehouses` to `purchase_orders` is one-to-many. Each purchase order has one destination warehouse.
- `purchase_orders` to `purchase_order_items` is one-to-many. Each purchase-order line belongs to one purchase order.
- `products` to `purchase_order_items` is one-to-many.
- `warehouses` and `products` have a many-to-many relationship through `inventory`.
- `inventory` uses a composite primary key: `(warehouse_id, product_id)`.
- `order_items` references the composite inventory key `(warehouse_id, product_id)`. The pair ensures that an order line is fulfilled from a warehouse where that product has an inventory row. It is one composite foreign key, not two independent foreign keys.
- `customers` to `orders` is one-to-many.
- `orders` to `order_items` is one-to-many.
- `orders` to `shipments` is one-to-zero-or-one because `shipments.order_id` has a UNIQUE constraint. An order can have no shipment or one shipment.
- `carriers` to `shipments` is one-to-many.
- `stock_transfers` references one product and two warehouse records: a source warehouse and a destination warehouse.
- `stock_audit` records inventory changes but intentionally has no foreign keys. Its `warehouse_id` and `product_id` values identify the affected inventory item conceptually; they are not declared foreign keys in the SQL schema.
- `suppliers.created_at` is a timestamp with a default of the current timestamp.
- A Pending order header can exist temporarily without order lines. The `sp_ship_order` procedure prevents an empty order from being shipped.
