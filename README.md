# OrderFlow | SME Order Management System

<p align="center">
  <img src="screenshots/dashboard.png" alt="OrderFlow Dashboard" width="100%">
</p>

<p align="center">
  <strong>A smarter way to manage customers, orders, inventory and daily business operations.</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-Framework-02569B?logo=flutter&logoColor=white" alt="Flutter">
  <img src="https://img.shields.io/badge/Dart-Language-0175C2?logo=dart&logoColor=white" alt="Dart">
  <img src="https://img.shields.io/badge/Supabase-Backend-3FCF8E?logo=supabase&logoColor=white" alt="Supabase">
  <img src="https://img.shields.io/badge/PostgreSQL-Database-4169E1?logo=postgresql&logoColor=white" alt="PostgreSQL">
  <img src="https://img.shields.io/badge/Platform-Android%20%7C%20Web-brightgreen" alt="Platforms">
  <img src="https://img.shields.io/badge/Course-SSW3401-orange" alt="Course">
</p>

---

## 🚀 Live Demo & Downloads

Try OrderFlow online or download the Android application.

| Platform | Link |
|---|---|
| 🌐 **Web Application** | [Open OrderFlow](https://orderflow-sme.netlify.app) |
| 📱 **Android Application** | [Download OrderFlow APK](https://drive.google.com/file/d/1W5ds4QnowusIOIG_Ta2_sDOBDIcVqwAQ/view?usp=sharing) |

**Note:** The web application works on modern browsers, including Chrome and Safari. The Android APK is only for Android devices. iPhone users can use the web application through Safari.

---

## Table of Contents

- [About the Project](#-about-the-project)
- [Project Objectives](#-project-objectives)
- [Team Members](#-team-members)
- [Key Features](#-key-features)
- [Application Preview](#-application-preview)
- [System Architecture](#-system-architecture)
- [Database Design and ERD](#-database-design-and-erd)
- [Application Workflows](#-application-workflows)
- [Stock Management](#-stock-management)
- [Security and Data Protection](#-security-and-data-protection)
- [Technology Stack](#-technology-stack)
- [Project Structure](#-project-structure)
- [Installation and Configuration](#-installation-and-configuration)
- [Database Functions](#-database-functions)
- [Testing and Evaluation](#-testing-and-evaluation)
- [Known Limitations](#-known-limitations)
- [Future Improvements](#-future-improvements)
- [Course Information](#-course-information)

---

## 📌 About the Project

**OrderFlow** is a mobile and web application developed to help small and medium-sized businesses manage their daily order operations more efficiently.

Many small online sellers receive customer orders through WhatsApp, Instagram and Facebook. Managing orders through different conversations, spreadsheets and manual records can lead to missed orders, inaccurate stock information and difficulties tracking payments.

OrderFlow addresses these problems by bringing essential business operations together in one application.

The system provides a central platform for managing:

- Customer information
- Products and inventory
- Customer orders
- Order and payment statuses
- Stock movements
- PDF invoices
- Business dashboards and reports

The application is developed using Flutter and Dart, with Supabase providing authentication and PostgreSQL database services.

It supports Android devices and desktop web browsers through Flutter Web.

## 🎯 Project Objectives

The main objective is to develop an application that makes order management easier and more organised for small online businesses.

The specific objectives are to:

1. Centralise customer information and order records.
2. Provide product and inventory management.
3. Support orders containing multiple products.
4. Automatically manage stock when orders are created, edited or cancelled.
5. Provide payment tracking and order status management.
6. Generate and share professional PDF invoices.
7. Provide dashboards and reports for monitoring business performance.

## 👥 Team Members

**Course:** SSW3401 – Mobile Application Development  
**Project:** Topic 3 – OrderFlow: SME Order Management  
**Group:** 01  
**University:** Universiti Putra Malaysia (UPM)

| No. | Team Member |
|---:|---|
| 1 | Dawood Nadeem |
| 2 | Nur Imanina Zafirah binti Kamaruzzaman |
| 3 | Zeng LiXin |
| 4 | Fawzia Moradi |
| 5 | Nurul Izzah Muhammad K.Y.Tiang |

**Lecturer:** Dr. Muhammad Daniel Hafiz bin Abdullah

## ✨ Key Features

### 1. Customer Management
- Add, edit and delete customer records.
- Store customer names, phone numbers and addresses.
- Record the ordering channel, such as WhatsApp, Instagram, Facebook, Walk-in or Other.
- Search and filter customers.
- View individual customer order histories.

### 2. Product Management
- Add, edit and delete products.
- Manage product names, prices and stock quantities.
- Search and filter products.
- Identify low-stock and out-of-stock products.
- Adjust stock manually with a recorded reason.

### 3. Order Management
- Create orders containing multiple products.
- Select existing customers and products.
- Validate available product quantities.
- Calculate order totals automatically.
- Search orders by customer, invoice number or order ID.
- Edit existing orders.
- Cancel orders while retaining their records.
- Manage order fulfilment statuses.

### 4. Stock Management
- Automatically deduct stock when order items are created.
- Restore stock when order items are removed or orders are cancelled.
- Prevent orders exceeding available stock.
- Record stock movements.
- Display stock quantities before and after each movement.

### 5. Payment Tracking
- Record payment methods.
- Track unpaid, partial and paid statuses.
- View unpaid and partially paid order values.
- Manage payment information independently from order fulfilment status.

### 6. Invoice Generation
- Generate PDF invoices for orders.
- Display customer and order information.
- Show product quantities, unit prices and totals.
- Share invoices through supported applications, such as WhatsApp and email.

### 7. Dashboard
- View business performance summaries.
- Monitor monthly revenue and total revenue.
- View orders waiting for fulfilment.
- Monitor unpaid and partially paid order values.
- Identify inventory alerts and best-selling products.

### 8. Reports and Analytics
- Select reporting periods: last 7 days, last 30 days, last 12 months or all time.
- View sales trends.
- Analyse order and payment status breakdowns.
- Review average order values.
- Identify best-selling products and inventory information.
- Exclude cancelled orders from sales figures.

### 9. Responsive Interface
OrderFlow adapts its navigation and layout to different screen sizes.

| Screen size | Navigation |
|---|---|
| Below 650 px | Bottom navigation bar |
| 650–999 px | Side navigation rail |
| 1000 px and above | Full desktop sidebar |

---

## 🖥️ Application Preview

The following screenshots show the actual OrderFlow application interface.

### Dashboard

<img src="screenshots/dashboard.png" alt="OrderFlow Dashboard" width="100%">

The dashboard provides an overview of business performance, including revenue, orders to fulfil and unpaid or partially paid amounts.

### Orders

<img src="screenshots/orders.png" alt="OrderFlow Orders Screen" width="100%">

The Orders screen allows users to review and manage customer orders.

### Products

<img src="screenshots/products.png" alt="OrderFlow Products Screen" width="100%">

The Products screen provides product information, prices and available stock quantities.

### Order Details

<img src="screenshots/order-details.png" alt="OrderFlow Order Details" width="100%">

The Order Details screen displays order information, payment status and available order-management actions.

### Invoices

<img src="screenshots/invoices.png" alt="OrderFlow Invoice" width="100%">

OrderFlow generates PDF invoices containing customer details, order items, quantities, prices and payment information.

### Reports and Analytics

<img src="screenshots/reports.png" alt="OrderFlow Reports" width="100%">

The Reports screen provides sales summaries, order information, sales trends and product performance.

---

## 🏗️ System Architecture

OrderFlow uses a two-tier architecture consisting of a Flutter client and a Supabase backend.

```mermaid
flowchart TB
    USER["Business Owner"]

    subgraph CLIENT["Flutter Client"]
        AUTH["Authentication Screen"]
        UI["Application Screens"]
        MODELS["Dart Models"]
        DB["Database Service"]
        PDF["Invoice PDF Service"]
    end

    subgraph BACKEND["Supabase Backend"]
        SA["Supabase Authentication"]
        PG["PostgreSQL Database"]
        RPC["Database Functions"]
        TR["Database Triggers"]
        RLS["Row Level Security"]
    end

    USER --> AUTH
    AUTH --> UI
    UI --> MODELS
    UI --> DB
    UI --> PDF
    DB <--> SA
    DB <--> PG
    DB --> RPC
    RPC --> PG
    PG --> TR
    PG --> RLS
```

### Architecture Components

| Component | Responsibility |
|---|---|
| Flutter Screens | Display information and collect user input |
| Dart Models | Represent customers, products, orders and order items |
| Database Service | Centralises communication with Supabase |
| Invoice Service | Generates PDF invoices and opens the sharing interface |
| Supabase Auth | Handles user registration, login and sessions |
| PostgreSQL | Stores business records and enforces database rules |
| Database Functions | Handle order creation, editing, cancellation and stock adjustment |
| Database Triggers | Automatically update inventory when order items are inserted or deleted |
| RLS | Restricts database access according to user ownership |

### Application Data Flow

1. A user signs in through Supabase Authentication.
2. Flutter displays the application interface.
3. Screens communicate with the database service.
4. The database service sends queries or RPC requests to Supabase.
5. PostgreSQL validates and processes the operation.
6. Database functions and triggers handle important business operations.
7. Updated information is returned to the application.

---

## 🗄️ Database Design and ERD

OrderFlow uses a relational PostgreSQL database hosted on Supabase.

The actual database contains five main business tables:

1. `customers`
2. `products`
3. `orders`
4. `order_items`
5. `stock_movements`

The tables are connected to Supabase Authentication through user identifiers and foreign-key relationships.

### Entity Relationship Diagram

The following Mermaid ERD represents the relationships shown in the Supabase Schema Visualizer.

```mermaid
erDiagram
    AUTH_USERS ||--o{ CUSTOMERS : owns
    AUTH_USERS ||--o{ PRODUCTS : owns
    AUTH_USERS ||--o{ ORDERS : owns
    AUTH_USERS ||--o{ STOCK_MOVEMENTS : creates

    CUSTOMERS ||--o{ ORDERS : places
    ORDERS ||--|{ ORDER_ITEMS : contains
    PRODUCTS o|--o{ ORDER_ITEMS : references

    PRODUCTS ||--o{ STOCK_MOVEMENTS : tracks
    ORDERS o|--o{ STOCK_MOVEMENTS : references

    AUTH_USERS {
        uuid id PK
    }

    CUSTOMERS {
        uuid id PK
        uuid user_id FK
        text name
        text phone
        text address
        text channel
        timestamptz created_at
    }

    PRODUCTS {
        uuid id PK
        uuid user_id FK
        text name
        numeric price
        int4 stock
        timestamptz created_at
    }

    ORDERS {
        uuid id PK
        uuid user_id FK
        uuid customer_id FK
        text status
        text payment_status
        text payment_method
        numeric total
        text notes
        timestamptz created_at
    }

    ORDER_ITEMS {
        uuid id PK
        uuid order_id FK
        uuid product_id FK
        text product_name
        numeric unit_price
        int4 quantity
    }

    STOCK_MOVEMENTS {
        uuid id PK
        uuid user_id FK
        uuid product_id FK
        text product_name
        text movement_type
        int4 quantity
        int4 stock_before
        int4 stock_after
        text reason
        uuid reference_order_id FK
        uuid created_by FK
        timestamptz created_at
    }
```

### Database Table Responsibilities

| Table | Purpose |
|---|---|
| `customers` | Stores customer details and ordering channels |
| `products` | Stores product names, prices and available stock |
| `orders` | Stores customer orders, payment details and order status |
| `order_items` | Stores the individual products and quantities in each order |
| `stock_movements` | Maintains a history of stock additions, deductions and restorations |

### Important Database Relationships

| Relationship | Type | Behaviour |
|---|---|---|
| `auth.users` → `customers` | One-to-many | Business records belong to a user |
| `auth.users` → `products` | One-to-many | Business records belong to a user |
| `auth.users` → `orders` | One-to-many | Business records belong to a user |
| `customers` → `orders` | One-to-many | A customer can have multiple orders |
| `orders` → `order_items` | One-to-many | An order contains multiple items |
| `products` → `order_items` | One-to-many | A product can appear in multiple order items |
| `products` → `stock_movements` | One-to-many | A product can have multiple stock records |
| `orders` → `stock_movements` | One-to-many | Stock movements can reference an order |

**Database integrity rules:**

- Deleting an order removes its associated order items through the configured cascade relationship.
- Deleting a customer with existing orders is restricted.
- Deleting a product preserves historical order information by allowing the order item's product reference to become null.
- Order items retain the product name and unit price recorded at the time of sale.

---

## 🔄 Application Workflows

### 1. User Journey

```mermaid
flowchart TD
    A([Open OrderFlow]) --> B["Sign Up or Login"]
    B --> C["Dashboard"]
    C --> D["Manage Customers"]
    C --> E["Manage Products"]
    D --> F["Create New Order"]
    E --> F
    F --> G["Select Customer"]
    G --> H["Add Products and Quantities"]
    H --> I["Validate Stock"]
    I --> J{"Stock Available?"}
    J -->|No| K["Display Validation Error"]
    K --> H
    J -->|Yes| L["Save Order"]
    L --> M["Track Payment and Order Status"]
    M --> N["Generate Invoice"]
    N --> O["Review Dashboard and Reports"]
```

### 2. Order Creation Workflow

The `create_order` database function handles order creation.

```mermaid
flowchart TD
    A([Create Order]) --> B["Check Authenticated User"]
    B --> C{"User Logged In?"}
    C -->|No| X["Reject Request"]
    C -->|Yes| D["Validate Order Items JSON"]
    D --> E["Verify Customer Ownership"]
    E --> F["Create Order Record"]
    F --> G["Process Each Order Item"]
    G --> H["Validate Product ID and Quantity"]
    H --> I["Lock Product Row FOR UPDATE"]
    I --> J{"Product Exists and Stock Available?"}
    J -->|No| X
    J -->|Yes| K["Insert Order Item"]
    K --> L["Calculate Item Subtotal"]
    L --> M{"More Items?"}
    M -->|Yes| G
    M -->|No| N["Calculate Final Order Total"]
    N --> O["Update Order Total"]
    O --> P([Return Order UUID])
```

### 3. Order Editing Workflow

When an order is edited, the database restores the previous quantities before processing the replacement items.

```mermaid
flowchart TD
    A([Edit Existing Order]) --> B["Validate User and Order Ownership"]
    B --> C["Lock Existing Order"]
    C --> D["Validate Customer"]
    D --> E["Delete Previous Order Items"]
    E --> F["AFTER DELETE Trigger Restores Old Stock"]
    F --> G["Update Order Information"]
    G --> H["Insert Replacement Order Items"]
    H --> I["AFTER INSERT Trigger Deducts New Stock"]
    I --> J["Calculate New Order Total"]
    J --> K["Update Order Total"]
    K --> L([Return Order UUID])
```

### 4. Order Cancellation Workflow

```mermaid
flowchart TD
    A([Cancel Order]) --> B["Authenticate User"]
    B --> C["Find and Lock Order"]
    C --> D{"Order Belongs to User?"}
    D -->|No| X["Reject Request"]
    D -->|Yes| E{"Already Cancelled?"}
    E -->|Yes| X
    E -->|No| F["Read Existing Order Items"]
    F --> G["Find Associated Products"]
    G --> H["Restore Product Stock"]
    H --> I["Insert Stock Restoration Records"]
    I --> J["Update Order Status"]
    J --> K["Set Status to Cancelled"]
    K --> L([Keep Order Record])
```

Cancelled orders retain their records and are excluded from sales figures while remaining visible in order status breakdowns.

---

## 📦 Stock Management

One of OrderFlow's important features is its database-level inventory management.

Instead of depending only on Flutter screens to update quantities, PostgreSQL triggers automatically handle stock changes when order items are inserted or deleted.

### Stock Trigger Architecture

```mermaid
flowchart TD
    A["Order Item Database Operation"] --> B{"Database Event"}

    B -->|AFTER INSERT| C["trg_adjust_stock"]
    B -->|AFTER DELETE| C

    C --> D["adjust_stock()"]

    D --> E{"Event Type"}

    E -->|INSERT| F["Validate Product and Quantity"]
    F --> G["Lock Product Row"]
    G --> H{"Enough Stock?"}
    H -->|No| X["Raise Error"]
    H -->|Yes| I["Deduct Product Stock"]
    I --> J["Record order_deduction"]

    E -->|DELETE| K["Find Associated Product"]
    K --> L["Validate User Permission"]
    L --> M["Restore Product Stock"]
    M --> N["Record order_restoration"]

    J --> O["stock_movements"]
    N --> O
```

### Verified Trigger Configuration

| Property | Actual configuration |
|---|---|
| Trigger | `trg_adjust_stock` |
| Table | `order_items` |
| Function | `adjust_stock` |
| Event | AFTER INSERT |
| Event | AFTER DELETE |
| Orientation | ROW |
| Status | Enabled |

### Stock Movement Records

The `stock_movements` table records:

- Product information
- Movement type
- Quantity changed
- Previous stock quantity
- Updated stock quantity
- Reason for the movement
- Associated order, where applicable
- User who created the record
- Timestamp

### Stock Movement Types

| Movement | Description |
|---|---|
| `order_deduction` | Stock deducted when an order item is inserted |
| `order_restoration` | Stock restored when an order is cancelled or an order item is deleted |
| Manual addition | Stock added through manual adjustment |
| Manual removal | Stock removed through manual adjustment |

The Stock History screen allows users to review recorded movements and understand changes to inventory.

---

## 🔐 Security and Data Protection

OrderFlow uses Supabase Authentication and PostgreSQL Row Level Security (RLS).

### Authentication

- Users register and log in using email and password.
- Supabase manages authentication sessions.
- The application displays the login screen when there is no active session.
- Database operations use the authenticated user's identity.

### Row Level Security

RLS is enabled on all five main business tables.

The visible policy names are:

| Table | Policy |
|---|---|
| `customers` | `own customers` |
| `products` | `own products` |
| `orders` | `own orders` |
| `order_items` | `own order items` |
| `stock_movements` | `own stock movements` |

The inspected `own customers` policy uses the following ownership conditions:

```sql
USING (
    user_id = auth.uid()
)
WITH CHECK (
    user_id = auth.uid()
);
```

This ensures that the policy restricts accessible customer records to the authenticated user and checks ownership when records are inserted or updated.

The other table policies are configured separately. Order-item access is controlled through the related order. The stock-movement policy shown in Supabase allows SELECT, and its Data API permissions are separately restricted.

### Database-Level Validation

The order functions also validate:

- User authentication.
- Customer ownership.
- Order ownership.
- Product ownership.
- Positive item quantities.
- Available stock.
- Existing order status before cancellation.

---

## 🛠️ Technology Stack

| Technology | Usage |
|---|---|
| Flutter | Cross-platform application framework |
| Dart | Application programming language |
| Supabase | Backend services |
| Supabase Auth | User authentication |
| PostgreSQL | Relational database |
| PL/pgSQL | Database functions and triggers |
| Visual Studio Code | Main development editor |
| Android Studio | Android emulator |
| Flutter Web | Browser-based application |
| `pdf` package | PDF invoice generation |
| `printing` package | Invoice preview and sharing |

### Development Environment

| Item | Version or environment |
|---|---|
| Flutter | 3.47.7 Stable |
| Dart | 3.13.5 |
| Dart SDK constraint | 3.3 or newer, below 4.0 |
| Android emulator | Pixel Emulator |
| Android version | Android 15 (API 35) |
| Web browser | Google Chrome |
| Backend | Supabase |

---

## 📁 Project Structure

The main application source code is organised into screens, services, models and configuration files.

```text
orderflow/
│
├── android/
│
├── ios/
│
├── web/
│
├── lib/
│   │
│   ├── screens/
│   │   ├── auth_screen.dart
│   │   ├── customers_screen.dart
│   │   ├── dashboard_screen.dart
│   │   ├── home_shell.dart
│   │   ├── invoices_screen.dart
│   │   ├── order_detail_screen.dart
│   │   ├── order_form_screen.dart
│   │   ├── orders_screen.dart
│   │   ├── products_screen.dart
│   │   ├── reports_screen.dart
│   │   └── stock_history_screen.dart
│   │
│   ├── services/
│   │   ├── db.dart
│   │   └── invoice.dart
│   │
│   ├── config.dart
│   ├── main.dart
│   ├── models.dart
│   └── utils.dart
│
├── screenshots/
│   ├── dashboard.png
│   ├── orders.png
│   ├── products.png
│   ├── order-details.png
│   ├── invoices.png
│   └── reports.png
│
├── supabase/
│
├── test/
│   └── widget_test.dart
│
├── .gitignore
├── analysis_options.yaml
├── pubspec.yaml
├── pubspec.lock
└── README.md
```

### Main Code Responsibilities

| File or folder | Responsibility |
|---|---|
| `lib/screens/` | Application screens and user interface |
| `lib/services/db.dart` | Supabase database operations and RPC calls |
| `lib/services/invoice.dart` | PDF invoice generation and sharing |
| `lib/models.dart` | Customer, Product, Order and OrderItem models |
| `lib/config.dart` | Application and Supabase configuration |
| `lib/utils.dart` | Shared helper functions |
| `lib/main.dart` | Application entry point |
| `screenshots/` | Application screenshots used in this README |
| `supabase/` | Supabase-related project files and database setup |
| `test/` | Flutter test files |

---

## 🚀 Installation and Configuration

Follow these steps to run OrderFlow locally.

### Prerequisites

Install the following tools:

- [Flutter SDK](https://docs.flutter.dev/get-started/install)
- [Dart SDK](https://dart.dev/get-dart)
- [Visual Studio Code](https://code.visualstudio.com/)
- [Android Studio](https://developer.android.com/studio)
- [Google Chrome](https://www.google.com/chrome/)

A Supabase project is also required.

### 1. Clone the Repository

```bash
git clone https://github.com/dawoodnadeem9914/OrderFlow.git
```

### 2. Open the Project

```bash
cd OrderFlow
```

Open the project folder in Visual Studio Code.

### 3. Install Dependencies

```bash
flutter pub get
```

### 4. Configure Supabase

Open:

```text
lib/config.dart
```

Configure the Supabase project URL and public anon/publishable client key using the configuration values already defined in the project.

**Security note:** Never put a Supabase service-role key inside the Flutter application or commit it to GitHub. Keep RLS enabled and use the appropriate public client key.

### 5. Configure the Database

Create or select a Supabase project.

Apply the project's database schema, required functions, triggers and policies using the SQL files provided in the `supabase/` directory and the verified database configuration.

The application requires these five main tables:

```text
customers
products
orders
order_items
stock_movements
```

It also uses database functions for order and stock operations.

### 6. Run on Android

Start an Android emulator or connect an Android device.

Check available devices:

```bash
flutter devices
```

Run the application:

```bash
flutter run
```

### 7. Run on Web

To run the Flutter Web version in Chrome:

```bash
flutter run -d chrome
```

### 8. Build an Android APK

```bash
flutter build apk --release
```

The generated APK can be found under:

```text
build/app/outputs/flutter-apk/
```

---

## ⚙️ Database Functions

OrderFlow uses PostgreSQL functions to handle important business operations.

| Function | Purpose | Return type |
|---|---|---|
| `create_order` | Creates an order and its items, validates stock and calculates the total | UUID |
| `edit_order` | Replaces order items, reconciles stock and recalculates the total | UUID |
| `cancel_order` | Restores stock and changes the order status to cancelled | VOID |
| `adjust_product_stock` | Handles manual product stock adjustment | INTEGER |
| `adjust_stock` | Trigger function for automatic stock deduction and restoration | TRIGGER |
| `rls_auto_enable` | Database event-trigger function | EVENT_TRIGGER |

### Order Creation

`create_order`:

- Checks user authentication.
- Validates the order item JSON array.
- Checks customer ownership.
- Creates the order record.
- Validates product ownership and quantities.
- Locks product rows using `FOR UPDATE`.
- Checks stock availability.
- Inserts order items.
- Calculates and updates the final order total.
- Returns the order UUID.

### Order Editing

`edit_order`:

- Checks order ownership.
- Locks the existing order.
- Deletes previous order items.
- Restores their stock through the DELETE trigger.
- Inserts replacement items.
- Deducts replacement quantities through the INSERT trigger.
- Recalculates the order total.

### Order Cancellation

`cancel_order`:

- Checks order ownership.
- Prevents repeated cancellation.
- Restores stock for associated order items.
- Records stock restoration movements.
- Updates the order status to `cancelled`.
- Keeps the order record.

---

## 🧪 Testing and Evaluation

OrderFlow was tested through functional testing, integration testing, usability testing and compatibility testing.

### Functional Test Results

The project report records the following results:

| Module | Test Cases | Passed | Failed |
|---|---:|---:|---:|
| Authentication | 4 | 4 | 0 |
| Customers | 4 | 4 | 0 |
| Products | 4 | 4 | 0 |
| Stock Management | 4 | 4 | 0 |
| Orders | 12 | 12 | 0 |
| Payment Tracking | 2 | 2 | 0 |
| Invoices | 3 | 3 | 0 |
| Order History | 2 | 2 | 0 |
| Dashboard | 2 | 2 | 0 |
| Reports | 3 | 3 | 0 |
| **Total** | **40** | **40** | **0** |

### Integration Testing

The following scenarios were tested:

- Complete order creation and invoice workflow.
- Creating, editing and cancelling orders.
- Stock restoration and stock movement history.
- Order information consistency across screens.
- Cancelled order handling in reports and invoices.
- Using the same account on Android and Web.
- Rejecting orders with insufficient stock.

### Usability Testing

Three participants who were not involved in development tested the main application features.

The tested activities included:

- Adding customers and products.
- Creating orders with multiple products.
- Updating order and payment statuses.
- Finding and sharing invoices.
- Checking orders waiting for fulfilment.

The participants provided positive feedback about the application's navigation, layout and ease of use.

### Compatibility Testing

| Platform | Environment | Result |
|---|---|---|
| Android | Pixel Emulator, Android 15 (API 35) | Pass |
| Desktop Web | Google Chrome | Pass |
| Phone Layout | Chrome narrow window | Pass |
| Tablet Layout | Chrome, 800 px window | Pass |

### Defect Resolution

An issue was identified during testing where updated product records appeared only after refreshing the page.

The issue was fixed, and product records now update correctly.

**Overall result:** All 40 functional test cases passed, with positive usability and compatibility testing results documented in the project report.

---

## ⚠️ Known Limitations

The current version has the following limitations:

1. **Single-seller accounts:** Each account manages its own business data. Shared workspaces and staff roles are not available.
2. **Internet connection:** The application requires an internet connection and does not support offline use.
3. **Payment processing:** The system records payment information but does not integrate with a payment gateway.
4. **Partial payments:** Partial payment status can be recorded, but exact amounts paid and outstanding balances are not stored.
5. **Customer communication:** Invoices can be shared through other applications, but messages are not sent directly from OrderFlow.
6. **Invoice regulations:** Generated invoices are business records and are not designed to satisfy specific tax invoice regulations.
7. **Testing scope:** Testing involved a small number of participants and sample data. A longer trial with a real business would be needed to measure actual business improvements.

## 🔮 Future Improvements

Possible improvements for future versions include:

| Improvement | Expected Benefit |
|---|---|
| Record partial payment amounts | Calculate remaining balances accurately |
| Customer order notifications | Improve customer communication |
| Staff accounts and roles | Support multiple employees |
| Low-stock notifications | Remind sellers when products need restocking |
| Product photos and barcode scanning | Improve product management |
| Export reports to PDF or CSV | Support business record keeping |
| Offline mode | Allow access without an internet connection |
| Improved database reporting | Support larger amounts of business data |

---

## 🎓 Course Information

| Item | Details |
|---|---|
| University | Universiti Putra Malaysia |
| Faculty | Faculty of Computer Science and Information Technology |
| Course | SSW3401 – Mobile Application Development |
| Project Topic | Topic 3 – E-Commerce and Retail |
| Project Name | OrderFlow – SME Order Management |
| Group | 01 |
| Lecturer | Dr. Muhammad Daniel Hafiz bin Abdullah |

---

## 📂 Repository

**GitHub:** [OrderFlow – SME Order Management](https://github.com/dawoodnadeem9914/OrderFlow)

---

<p align="center">
  <strong>OrderFlow</strong>
  <br>
  Making everyday business order management simpler, clearer and more organised.
  <br><br>
  Developed as a group project for SSW3401 – Mobile Application Development.
</p>
