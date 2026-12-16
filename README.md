<div align="center">

<img src="web/icons/Icon-192.png" alt="OrderFlow logo" width="96" />

# OrderFlow

### SME Order Management System & Multi-Shop Marketplace

*Orders, stock, customers, invoices and an online marketplace for small businesses, in one Flutter app.*

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.x-0175C2?style=for-the-badge&logo=dart&logoColor=white)](https://dart.dev)
[![Supabase](https://img.shields.io/badge/Supabase-Backend-3ECF8E?style=for-the-badge&logo=supabase&logoColor=white)](https://supabase.com)
[![PostgreSQL](https://img.shields.io/badge/PostgreSQL-RLS%20%2B%20RPC-4169E1?style=for-the-badge&logo=postgresql&logoColor=white)](https://www.postgresql.org)

![Android](https://img.shields.io/badge/Android-Supported-3DDC84?logo=android&logoColor=white)
![Web](https://img.shields.io/badge/Web-Supported-0F8B83?logo=googlechrome&logoColor=white)
![Tests](https://img.shields.io/badge/Functional%20tests-40%2F40%20passed-success)
![Migrations](https://img.shields.io/badge/DB%20migrations-16-14243A)
![Course](https://img.shields.io/badge/UPM-SSW3401-8A1538)

[**🌐 Live Web App**](https://orderflow-my.netlify.app) · [**📱 Download APK**](https://drive.google.com/file/d/1W5ds4QnowusIOIG_Ta2_sDOBDIcVqwAQ/view?usp=sharing) · [**📖 Setup Guide**](#-installation-and-configuration) · [**🗄️ Database**](#-database-design)

</div>

---

## 📑 Table of Contents

| | | |
|---|---|---|
| 1. [About the Project](#-about-the-project) | 8. [Order Lifecycle](#-order-lifecycle) | 15. [Project Structure](#-project-structure) |
| 2. [Highlights](#-highlights) | 9. [Stock Management](#-stock-management--low-stock-alerts) | 16. [Installation](#-installation-and-configuration) |
| 3. [Team Members](#-team-members) | 10. [Notifications](#-real-time-notifications) | 17. [Database Migrations](#-database-migrations) |
| 4. [Key Features](#-key-features) | 11. [Duplicate Prevention](#-duplicate-customer-prevention) | 18. [Build & Release](#-build--release) |
| 5. [Application Preview](#-application-preview) | 12. [Security](#-security-and-data-protection) | 19. [Testing](#-testing-and-evaluation) |
| 6. [System Architecture](#-system-architecture) | 13. [Database Design](#-database-design) | 20. [Limitations & Roadmap](#-known-limitations) |
| 7. [User Journeys](#-user-journeys) | 14. [Technology Stack](#-technology-stack) | 21. [Course Information](#-course-information) |

---

## 📌 About the Project

Many small and medium enterprises (SMEs) in Malaysia take orders through **WhatsApp, Instagram, Facebook or walk-ins** and keep track in notebooks or spreadsheets. Orders get lost, stock numbers drift, and it is hard to know who still has to pay.

**OrderFlow** solves this with **two apps in one**:

| 🏪 For business owners | 🛍️ For customers |
|---|---|
| Run the whole shop: customers, products with photos, orders, stock, payments, PDF invoices, reports and an online shop. | Browse a **marketplace of every listed shop**, fill **one cart from many shops**, check out once and track every order live. |

All business rules (prices, stock, delivery fees, who can see what) are enforced **inside the database**, so the system stays correct and secure on every device.

### 🎯 Project Objectives

1. Replace manual order tracking with one reliable digital system for SMEs.
2. Keep **stock accurate automatically** for every order, edit and cancellation.
3. Track **payment status** and produce professional **one-page PDF invoices**.
4. Give owners a clear **dashboard and reports** with **CSV export** for decision making.
5. Let customers **order online from any shop** with pickup or delivery.
6. Protect each business's data with **authentication and Row Level Security**.
7. Work well on **phones, tablets and computers** (Android and Web).

---

## ✨ Highlights

```mermaid
mindmap
  root((OrderFlow))
    Owner app
      Dashboard and Needs attention
      Orders and PDF invoices
      Products with photos
      Stock history and low-stock alerts
      Customers and merge duplicates
      Reports and CSV export
      Shop settings and marketplace
    Customer app
      Multi-shop marketplace
      Saved cart on every device
      One checkout, one order per shop
      Order tracker and alerts
      Profile and account deletion
    Platform
      Supabase Auth
      PostgreSQL RLS and RPC
      Triggers
      Storage 2 MB images
      Realtime notifications
```

---

## 👥 Team Members

<div align="center">

**Group 01**

| # | Name |
|:-:|---|
| 1 | Dawood Nadeem |
| 2 | Nur Imanina Zafirah binti Kamaruzzaman |
| 3 | Zeng LiXin |
| 4 | Fawzia Moradi |
| 5 | Nurul Izzah Muhammad K.Y.Tiang |

</div>

---

## 🚀 Key Features

### 🏪 Business owner

| Module | Capabilities |
|---|---|
| **📊 Dashboard** | Today's sales, today's orders and new orders · business overview · 7-day revenue chart · **Needs attention** (new, preparing, ready, unpaid, low stock) · top products · recent orders |
| **🧾 Orders** | Create, edit, cancel · status *Pending → Processing → Ready → Shipped → Completed* · payment *Unpaid / Partial / Paid* · pickup or delivery with fee · search and filters · **CSV export** |
| **📄 Invoices** | Professional PDF that **always fits one page** · download, print or share |
| **📦 Products** | Price, stock, category, description, **photo (≤ 2 MB)** · **“Warn me at” low-stock level per product** · search |
| **🔄 Stock history** | Every stock change recorded automatically (sale, edit, cancel, manual adjustment) |
| **👤 Customers** | Contacts by channel · profile with order activity · **live “already exists” check** · **Review & Merge** duplicates |
| **📈 Reports** | Today / 7 days / 30 days / this month / last month / 12 months / all time / **custom dates** · sales trend · status and payment breakdowns · **payment methods, pickup vs delivery, app vs owner orders, top customers, top products** · **CSV export** |
| **⚙️ Shop settings** | Name, logo, **shop code**, show/hide in **marketplace**, pickup address, **delivery fee**, privacy policy, delete account |
| **✉️ Invitations** | Single-use codes for new or existing customers · filter, revoke, delete |
| **🔔 Notifications** | Real-time: new orders, low / out of stock, possible duplicate customer |

### 🛍️ Customer

| Module | Capabilities |
|---|---|
| **📝 Sign up** | *I'm a customer* / *I run a business* · **live check** that email and phone are not already registered · **email confirmed with a code** · **forgot password** (code by email, then a new password) |
| **🏬 Marketplace** | Every listed shop and its products · search products or shops · categories · shop pages with pickup address and delivery fee |
| **🛒 Cart** | Products from **many shops in one cart** · **saved in the database** (kept after sign-out, on any device) |
| **💳 Checkout** | **One “Place order” button** → **one order per shop**, all-or-nothing · pickup/delivery chosen per shop |
| **📦 My orders** | Shop name, live status tracker, delivery details, invoice download |
| **🔔 Alerts** | When an order is ready, paid, cancelled and more |
| **🙍 Profile** | Details and photo · privacy policy · sign out · **delete my account** |

---

## 📱 Application Preview

| Dashboard | Orders | Products |
|:-:|:-:|:-:|
| ![Dashboard](screenshots/dashboard.png) | ![Orders](screenshots/orders.png) | ![Products](screenshots/products.png) |
| **Order Details** | **Invoices** | **Reports & Analytics** |
| ![Order details](screenshots/order-details.png) | ![Invoices](screenshots/invoices.png) | ![Reports](screenshots/reports.png) |

> 💡 Add `marketplace.png`, `cart.png`, `shop-settings.png` and `login.png` to `screenshots/` to show the customer side too.

---

## 🏗️ System Architecture

```mermaid
flowchart TB
    subgraph Clients["📱 Clients"]
        AND["Android app"]
        WEB["Web app (Netlify)"]
    end

    subgraph Flutter["Flutter application"]
        direction TB
        UI["Screens<br/>Owner shell + Customer tabs"]
        SRV["Services<br/>db · invoice · images · export · account"]
        UI --> SRV
    end

    subgraph Supabase["☁️ Supabase"]
        direction TB
        AUTH["🔐 Auth<br/>email + password"]
        API["PostgREST API<br/>tables + RPC"]
        PG[("🐘 PostgreSQL<br/>RLS · functions · triggers")]
        STO["🗂️ Storage<br/>orderflow-images"]
        RT["⚡ Realtime<br/>notifications"]
        API --> PG
        PG --> RT
    end

    AND --> Flutter
    WEB --> Flutter
    SRV -->|sign in / sign up| AUTH
    SRV -->|queries + RPC| API
    SRV -->|upload / view images| STO
    RT -->|live badges| UI
```

| Layer | Responsibility |
|---|---|
| **Screens** | Material 3 UI, responsive layouts (sidebar on desktop, bottom tabs on phones) |
| **`services/db.dart`** | Single data-access layer with friendly error messages |
| **Supabase Auth** | Accounts and sessions; account type stored by a sign-up trigger |
| **PostgreSQL** | RLS on every table; secure `SECURITY DEFINER` RPC functions; triggers for stock, notifications, alerts and duplicate checks |
| **Storage** | Logos, product photos, avatars in each user's own folder (2 MB, JPG/PNG/WebP) |
| **Realtime** | Live notification badges |

---

## 🧭 User Journeys

### Sign-up and routing

```mermaid
flowchart TD
    A([Open OrderFlow]) --> B{Signed in?}
    B -- No --> C[Sign in / Create account]
    C --> D{Account type}
    D -- "I run a business" --> E[Enter business name]
    D -- "I'm a customer" --> F[Enter name, phone, address]
    E --> G{Email already used?}
    F --> H{Email or phone already used?}
    G -- Yes --> C
    H -- Yes --> C
    G -- No --> I[(Trigger: role = owner<br/>create business + shop code)]
    H -- No --> J[(Trigger: role = customer)]
    B -- Yes --> K{Role}
    I --> K
    J --> K
    K -- owner --> L[🏪 Owner dashboard]
    K -- customer --> M[🛍️ Customer marketplace]
```

### Customer shopping journey

```mermaid
flowchart LR
    A[🏬 Browse marketplace] --> B[🔍 Search / filter / open shop]
    B --> C[➕ Add products<br/>from any shop]
    C --> D[(🛒 Cart saved<br/>in database)]
    D --> E[Open cart<br/>grouped by shop]
    E --> F[Choose pickup or delivery<br/>per shop]
    F --> G[Payment method + address]
    G --> H{Place order}
    H -- "any shop fails" --> I[❌ Nothing placed,<br/>cart kept]
    H -- "all OK" --> J[✅ One order per shop<br/>one invoice each]
    J --> K[📦 Track in My Orders]
    K --> L[🔔 Alerts on every change]
```

### Multi-shop checkout (server side)

```mermaid
sequenceDiagram
    autonumber
    actor C as Customer
    participant App as Flutter app
    participant RPC as customer_checkout_all()
    participant DB as PostgreSQL
    participant O as Shop owners

    C->>App: Place order (2 shops)
    App->>RPC: items grouped by shop + fulfilment
    Note over RPC,DB: One transaction (all-or-nothing)
    loop For each shop
        RPC->>DB: Check shop is open + listed or joined
        RPC->>DB: Read real prices, stock and delivery fee
        alt First order from this shop
            RPC->>DB: Create customer record for the shop
        end
        RPC->>DB: Insert order + items
        DB->>DB: trg_adjust_stock deducts stock
        DB-->>O: trg_notify_order_insert → "New order"
    end
    RPC-->>App: Invoice IDs (one per shop)
    App-->>C: "2 orders placed successfully!"
```

### Owner daily workflow

```mermaid
flowchart LR
    A[📊 Dashboard<br/>Needs attention] --> B[🧾 Accept new order]
    B --> C[Processing]
    C --> D[Ready]
    D --> E{Pickup or delivery}
    E -- Pickup --> F[Completed]
    E -- Delivery --> G[Shipped] --> F
    F --> H[💰 Mark as paid]
    H --> I[📄 Share invoice]
    I --> J[📈 Reports and CSV]
```

---

## 🔁 Order Lifecycle

```mermaid
stateDiagram-v2
    [*] --> Pending: Order placed
    Pending --> Processing: Owner accepts
    Processing --> Ready: Packed
    Ready --> Shipped: Delivery
    Ready --> Completed: Picked up
    Shipped --> Completed: Delivered
    Pending --> Cancelled: Cancel
    Processing --> Cancelled: Cancel
    Ready --> Cancelled: Cancel
    Cancelled --> [*]: Stock returned
    Completed --> [*]

    state Payment {
        [*] --> Unpaid
        Unpaid --> Partial
        Unpaid --> Paid
        Partial --> Paid
    }
```

Every status or payment change sends the customer a notification automatically (`trg_notify_order_update`).

---

## 📦 Stock Management & Low-Stock Alerts

```mermaid
flowchart TD
    A[Order item inserted / edited / deleted<br/>or order cancelled] --> B[["trg_adjust_stock"]]
    M[Manual adjustment<br/>adjust_product_stock] --> C
    B --> C[Update products.stock]
    C --> D[(stock_movements<br/>history row)]
    C --> E[["trg_check_low_stock"]]
    E --> F{stock ≤ warn level?}
    F -- No --> G[Reset alert flag]
    F -- Yes --> H{Already alerted?}
    H -- Yes --> I[Do nothing<br/>no spam]
    H -- No --> J{stock = 0?}
    J -- Yes --> K[🔔 Out of stock: product]
    J -- No --> L[🔔 Low stock: only N left]
```

| Movement type | When |
|---|---|
| **Sale** | Item added to an order |
| **Edit** | Item quantity changed (difference only) |
| **Return** | Item removed or order cancelled |
| **Adjustment** | Owner restock / correction with a reason |

---

## 🔔 Real-Time Notifications

```mermaid
flowchart LR
    subgraph Events
        E1[New order]
        E2[Status / payment changed]
        E3[Low or out of stock]
        E4[Possible duplicate customer]
    end
    E1 -->|to owner| N[(notifications table)]
    E2 -->|to customer| N
    E3 -->|to owner| N
    E4 -->|to owner| N
    N -->|Supabase Realtime| B[🔴 Unread badge<br/>sidebar / Alerts tab]
    B --> R[Tap → mark as read]
```

---

## 🧬 Duplicate Customer Prevention

```mermaid
flowchart TD
    A{Who adds the customer?}
    A -- "Owner types name / phone" --> B[Live check in the form]
    B --> C{Same name or phone<br/>already in list?}
    C -- Yes --> D[⚠️ Already exists<br/>Open existing or change it]
    C -- No --> E[Save]
    E --> F[["trg_customer_not_duplicate<br/>(database double-check)"]]
    A -- "Customer orders from a new shop" --> G[Create customer record<br/>for that shop]
    G --> H{Looks like an existing<br/>customer?}
    H -- Yes --> I[🔔 Notify owner<br/>+ Review banner]
    I --> J[Owner chooses which to keep<br/>→ merge_customers]
    J --> K[Orders + app link moved,<br/>duplicate removed]
    H -- No --> L[Done]
```

> 🔒 Customers are **never linked automatically by phone number**. Phone numbers are not verified by SMS, so automatic linking would let anyone see another person's orders. The owner, who knows the customer, decides.

---

## 🛡️ Security and Data Protection

```mermaid
flowchart LR
    U[Request from app] --> A{Authenticated?}
    A -- No --> X1[❌ Rejected]
    A -- Yes --> R{RLS policy<br/>allows this row?}
    R -- No --> X2[❌ No rows / denied]
    R -- Yes --> T{Sensitive action?}
    T -- "No (read own data)" --> OK[✅ Data returned]
    T -- "Yes (checkout, join, merge...)" --> F[RPC function re-checks<br/>role · owner · stock · price · fee]
    F -- invalid --> X3[❌ Friendly error]
    F -- valid --> OK2[✅ Saved]
```

| Layer | Protection |
|---|---|
| **Authentication** | Supabase Auth; live duplicate email/phone check at sign-up; password reset with a code sent by email |
| **Row Level Security** | On every table; owners only see their own shop; customers only their own account, orders and the products of shops they may see |
| **Server-side validation** | Prices, stock, customer IDs and roles from the app are **never trusted**; RPC functions re-check everything |
| **Invitations** | Single-use, expiring, revocable; other customers' tokens are never exposed |
| **Storage** | Upload only into your own folder; 2 MB and image types enforced by the bucket |
| **Privacy** | Malaysia PDPA 2010 privacy policy (in-app + `web/privacy.html`); in-app account deletion |
| **Health check** | `supabase/check_database.sql` shows **OK / MISSING** for every table, policy, function and trigger |

---

## 🗄️ Database Design

```mermaid
erDiagram
    AUTH_USERS ||--|| USER_ROLES : "has role"
    AUTH_USERS ||--o| BUSINESSES : owns
    AUTH_USERS ||--o| CUSTOMER_ACCOUNTS : "customer details"
    AUTH_USERS ||--o{ CUSTOMER_CART_ITEMS : "saved cart"
    AUTH_USERS ||--o{ NOTIFICATIONS : receives
    BUSINESSES ||--o{ PRODUCTS : sells
    BUSINESSES ||--o{ CUSTOMERS : "customer list"
    BUSINESSES ||--o{ ORDERS : receives
    BUSINESSES ||--o{ CUSTOMER_PORTAL_INVITATIONS : sends
    CUSTOMERS ||--o{ ORDERS : places
    ORDERS ||--|{ ORDER_ITEMS : contains
    PRODUCTS ||--o{ ORDER_ITEMS : "sold as"
    PRODUCTS ||--o{ STOCK_MOVEMENTS : "history"
    PRODUCTS ||--o{ CUSTOMER_CART_ITEMS : "in cart"

    BUSINESSES {
        uuid owner_user_id PK
        text name
        text join_code
        bool marketplace_listed
        bool pickup_enabled
        bool delivery_enabled
        numeric delivery_fee
        text logo_path
    }
    PRODUCTS {
        uuid id PK
        uuid user_id FK
        text name
        numeric price
        int stock
        int low_stock_level
        text category
        text image_path
    }
    CUSTOMERS {
        uuid id PK
        uuid user_id FK
        text name
        text phone
        text channel
        uuid portal_user_id FK
    }
    ORDERS {
        uuid id PK
        uuid user_id FK
        uuid customer_id FK
        text status
        text payment_status
        text fulfillment
        numeric delivery_fee
        numeric total
    }
    ORDER_ITEMS {
        uuid id PK
        uuid order_id FK
        uuid product_id FK
        text product_name
        numeric unit_price
        int quantity
    }
```

| Table | Purpose |
|---|---|
| `user_roles` | Owner or customer account type |
| `businesses` | Shop profile, join code, marketplace listing, pickup/delivery settings and fee |
| `customer_accounts` | A customer's own details (one phone number per account) |
| `customers` | Each shop's customer list; `portal_user_id` links to an app account (one record per shop) |
| `products` | Products with price, stock, category, photo and low-stock level |
| `orders` / `order_items` | Orders with status, payment, fulfilment, fee and total; item lines keep the price at time of sale |
| `stock_movements` | Complete stock history |
| `customer_portal_invitations` | Single-use invitation codes |
| `customer_cart_items` | Saved cart (product + quantity only) |
| `notifications` | In-app alerts |

<details>
<summary><b>🔧 Key database functions (RPC)</b></summary>

| Function | Purpose |
|---|---|
| `create_order` / `edit_order` / `cancel_order` | Owner order management with stock handling |
| `customer_checkout_all` | One checkout → one order per shop (all-or-nothing) |
| `marketplace_shops` | Shops a customer can order from |
| `join_business` / `accept_customer_portal_invitation` | Join hidden shops with a code |
| `merge_customers` | Merge duplicate customer records |
| `signup_check` | Live email / phone availability |
| `sales_report` | All report figures for a period, computed in the database |
| `update_my_business_*` | Shop name, logo, delivery, marketplace settings |
| `delete_my_account` | Account deletion (owner or customer) |

</details>

---

## 🧰 Technology Stack

| Layer | Technology |
|---|---|
| **Frontend** | Flutter 3 · Dart 3 · Material 3 |
| **Backend** | Supabase: PostgreSQL · Auth · Storage · Realtime |
| **PDF** | `pdf` · `printing` |
| **Images** | `image_picker` |
| **Data** | `supabase_flutter` · `intl` |
| **CI** | GitHub Actions: `supabase-health-check.yml` |
| **Tools** | VS Code · Android Studio · Chrome DevTools · Supabase SQL Editor |

---

## 🗂️ Project Structure

```text
OrderFlow/
├── lib/
│   ├── main.dart                     # App start, theme, sign-in routing
│   ├── config.dart                   # Supabase URL + publishable key
│   ├── models.dart                   # Customer, Product, Order, OrderItem
│   ├── utils.dart                    # Money format, statuses, toast
│   ├── services/
│   │   ├── db.dart                   # All database calls + friendly errors
│   │   ├── invoice.dart              # One-page PDF invoices
│   │   ├── images.dart               # Upload / show / delete pictures
│   │   ├── export.dart               # CSV export (Excel / Sheets)
│   │   └── account.dart              # Delete-my-account flow
│   ├── widgets/
│   │   └── customer_portal_invitation_button.dart
│   └── screens/
│       ├── auth_screen.dart          # Sign in / create account
│       ├── reset_password_screen.dart # Forgot password: email → code → new password
│       ├── verify_email_screen.dart  # Confirm email with a code after sign-up
│       ├── home_shell.dart           # Owner navigation
│       ├── dashboard_screen.dart     # Owner dashboard
│       ├── orders_screen.dart        # Orders list + CSV
│       ├── order_form_screen.dart    # Create / edit order
│       ├── order_detail_screen.dart  # Status, payment, invoice
│       ├── invoices_screen.dart
│       ├── products_screen.dart      # Products, photos, warn level
│       ├── stock_history_screen.dart
│       ├── customers_screen.dart     # Customers + merge duplicates
│       ├── reports_screen.dart       # Reports + CSV
│       ├── shop_settings_screen.dart # Shop, marketplace, delivery
│       ├── invitations_screen.dart
│       ├── notifications_screen.dart
│       ├── customer_portal_screen.dart   # Marketplace + tabs
│       ├── customer_product_screen.dart
│       ├── customer_cart_screen.dart     # Multi-shop cart + checkout
│       ├── customer_orders_screen.dart   # My orders + tracker
│       ├── customer_profile_screen.dart
│       └── privacy_policy_screen.dart
├── supabase/
│   ├── schema.sql                    # Base tables
│   ├── check_database.sql            # Health check
│   └── migrations/                   # 001 → 016
├── web/privacy.html                  # Public privacy policy
├── android/key.properties.example    # Release signing template
└── LAUNCH_CHECKLIST.md               # Play Store guide
```

---

## ⚙️ Installation and Configuration

```mermaid
flowchart LR
    A[1. Clone repo] --> B[2. flutter pub get]
    B --> C[3. Run schema.sql<br/>+ migrations 001→016]
    C --> D[4. Run check_database.sql<br/>all OK]
    D --> E[5. Set lib/config.dart]
    E --> F[6. Set Auth Site URL]
    F --> G[7. flutter run]
```

**Prerequisites**: [Flutter SDK](https://docs.flutter.dev/get-started/install) (includes [Dart](https://dart.dev/get-dart)) · [VS Code](https://code.visualstudio.com/) or [Android Studio](https://developer.android.com/studio) · [Google Chrome](https://www.google.com/chrome/) · a free [Supabase](https://supabase.com) project

1. **Clone the repository**
   ```bash
   git clone https://github.com/dawoodnadeem9914/OrderFlow.git
   cd OrderFlow
   ```
2. **Install packages**
   ```bash
   flutter pub get
   ```
3. **Create the database**: Supabase → **SQL Editor** → run `supabase/schema.sql`, then every file in `supabase/migrations/` **in number order (001 → 016)**.
4. **Verify**: run `supabase/check_database.sql`. Every row should say **OK**.
5. **Connect the app**: set the project URL and publishable (anon) key in `lib/config.dart` (Supabase → Project Settings → API).
   > ⚠️ Never put the `service_role` key in the app.
6. **Auth settings**: Supabase → Authentication → URL Configuration → **Site URL** = where the web app is hosted.
7. **Run**
   ```bash
   flutter devices
   flutter run -d chrome    # Web
   flutter run              # Android phone / emulator
   ```
8. **Try it**: create a **business** account (add products, set delivery in Shop settings) and a **customer** account, then order from the marketplace.

---

## 🧱 Database Migrations

```mermaid
timeline
    title Database evolution
    Foundation : 001 Customer portal : 002 Account roles : 003 Checkout : 004 Invitations
    Hardening : 005 Security fixes : 006 Order history : 007 Multi-business and sign-up
    Shop and catalogue : 008 Images and catalogue : 009 Delete invitations : 010 Delivery and notifications
    Marketplace : 011 Marketplace : 012 Saved cart : 013 Checkout all shops
    Data quality and reports : 014 Merge customers : 015 No duplicates : 016 Reports, alerts, account deletion
```

| # | File | Adds |
|:-:|---|---|
| 001 | `customer_portal_foundation` | Customer portal base |
| 002 | `account_roles` | Owner / customer roles |
| 003 | `customer_checkout` | Server-side checkout |
| 004 | `customer_portal_invitations` | Invitation codes |
| 005 | `portal_security_fixes` | Owner-only writes, stock trigger fix |
| 006 | `customer_order_history` | Customer order history |
| 007 | `multi_business_and_signup` | Many businesses, shop codes, sign-up |
| 008 | `shop_images_and_catalog` | Photos, categories, storage bucket |
| 009 | `delete_invitations` | Delete invitations |
| 010 | `orders_delivery_notifications` | Ready status, delivery fee, notifications |
| 011 | `marketplace` | Marketplace; customers in many shops |
| 012 | `saved_cart` | Cart saved in the database |
| 013 | `checkout_all_shops` | One checkout, one order per shop |
| 014 | `merge_customers` | Merge duplicates |
| 015 | `no_duplicate_customers` | Live duplicate checks + rules |
| 016 | `reports_alerts_account_deletion` | Reports, low-stock alerts, delete account |

---

## 📦 Build & Release

```mermaid
flowchart LR
    S[Source code] --> A[flutter build apk --release]
    S --> B[flutter build appbundle --release]
    S --> W[flutter build web --release]
    A --> A1[📱 APK<br/>direct install]
    B --> B1[🏪 Google Play<br/>.aab upload]
    W --> W1[🌐 Netlify<br/>+ privacy.html]
```

| Output | Path |
|---|---|
| APK | `build/app/outputs/flutter-apk/` |
| App bundle (Play Store) | `build/app/outputs/bundle/release/` |
| Website | `build/web/` |

✅ **Launch-ready**: app name *OrderFlow* · adaptive icon · app ID `com.orderflow.app` · internet permission · release signing (`android/key.properties`, template included, never committed) · privacy policy · account deletion. Step-by-step guide: **[`LAUNCH_CHECKLIST.md`](LAUNCH_CHECKLIST.md)**.

---

## 🧪 Testing and Evaluation

### Version 1: functional testing (owner app)

| Module | Cases | Passed |
|---|:-:|:-:|
| Authentication | 4 | ✅ 4 |
| Customers | 4 | ✅ 4 |
| Products | 4 | ✅ 4 |
| Stock Management | 4 | ✅ 4 |
| Orders | 12 | ✅ 12 |
| Payment Tracking | 2 | ✅ 2 |
| Invoices | 3 | ✅ 3 |
| Order History | 2 | ✅ 2 |
| Dashboard | 2 | ✅ 2 |
| Reports | 3 | ✅ 3 |
| **Total** | **40** | **✅ 40 · ❌ 0** |

### Version 2: customer portal & marketplace

Each database migration was tested with SQL scripts as **owner, customer and anonymous** users on a test database, then every feature was tested in the running app.

| Area | Verified |
|---|---|
| 🔐 Security | Customers cannot write owner data; owners cannot see other shops; used, revoked or expired invitations refused |
| 🏬 Marketplace | Listed vs hidden shops; first order joins the shop; one account in many shops |
| 💳 Checkout | Multi-shop, all-or-nothing; prices, stock and fees from the database |
| 🛒 Cart | Kept after sign-out and across devices; private to each user |
| 🔔 Notifications | New order, status/payment, low stock, duplicates |
| 👤 Customers | Live duplicate warnings; merge moves orders and app link |
| 📈 Reports | Totals, breakdowns and CSV files match the orders |
| 🙍 Account | Customer and owner deletion; other shops untouched |
| 📱 Devices | Phone (360 px), tablet (900 px) and desktop layouts |

---

## ⚠️ Known Limitations

1. **No online payment gateway yet**: payment method and status are recorded, but money is not collected in the app.
2. Partial payments are a status only; amounts paid and balances are not stored.
3. Requires an internet connection (no offline mode).
4. One login per business (no staff accounts).
5. Phone numbers are not SMS-verified, so duplicates are merged by the owner.
6. Invoices are not designed for formal e-Invoice / tax rules.
7. Notifications are in-app only (no phone push yet).
8. Testing used small sample data and few participants.

## 🛣️ Future Improvements

```mermaid
flowchart LR
    P4["💳 Phase 4<br/>Online payments<br/>FPX · cards · e-wallets"] --> N1["📲 Push notifications"]
    N1 --> N2["👥 Staff accounts<br/>and roles"]
    N2 --> N3["📷 Barcode scanning"]
    N3 --> N4["📴 Offline mode"]
    N4 --> N5["🧾 e-Invoice + PDF reports"]
```

---

## 🎓 Course Information

<div align="center">

| | |
|---|---|
| **Course** | SSW3401 Mobile Application Development |
| **University** | Universiti Putra Malaysia (UPM) |
| **Lecturer** | Dr. Muhammad Daniel Hafiz bin Abdullah |
| **Group** | Group 01 |

<br/>

**OrderFlow**: built with 💙 using Flutter and Supabase by Group 01

[⬆ Back to top](#orderflow)

</div> 