
# FoodRush ER diagram

```mermaid
erDiagram
    RESTAURANTS ||--o{ DISHES : serves
    RESTAURANTS ||--o{ ORDERS : receives
    CUSTOMERS ||--o{ ORDERS : places
    RIDERS |o--o{ ORDERS : delivers
    ORDERS ||--|{ ORDER_ITEMS : contains
    DISHES ||--o{ ORDER_ITEMS : included_in

    RESTAURANTS {
        int restaurant_id PK
        string name
        string cuisine
        string city
        string area
        float rating
        date joined_on
    }

    DISHES {
        int dish_id PK
        int restaurant_id FK
        string dish_name
        string category
        boolean is_veg
        float price
    }

    CUSTOMERS {
        int customer_id PK
        string name
        string city
        string area
        string segment
        date signup_date
    }

    RIDERS {
        int rider_id PK
        string name
        string vehicle
        date joined_on
    }

    ORDERS {
        int order_id PK
        int customer_id FK
        int restaurant_id FK
        int rider_id FK
        datetime order_ts
        string status
        string payment_mode
        int delivery_minutes
        int customer_rating
    }

    ORDER_ITEMS {
        int order_id PK, FK
        int dish_id PK, FK
        int qty
        float unit_price
    }
```
