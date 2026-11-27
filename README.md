# oline_shop

Flutter storefront and demo checkout.

## MariaDB catalog and authentication

1. In phpMyAdmin, select the existing **online_shop** database. If this is a
   fresh database with no `products` table, import
   [backend/products.sql](backend/products.sql) first.
2. Import [backend/categories.sql](backend/categories.sql) to create the shared
   category list and link the existing products to their categories.
3. With **online_shop** selected, open **Import**, select
   [backend/auth.sql](backend/auth.sql), and click **Import**. This creates
   `users`, `auth_sessions`, and `profile_image_chunks` and adds the full name
   and phone fields used by Account Settings. Reapply this migration before
   deploying the updated API to an existing database. It preserves existing
   catalog rows and accounts.

Run the following from the project root in PowerShell. Set `DB_USER` to your
MariaDB account. Press Enter at the database password prompt if that account
has a blank password.

```powershell
if (-not (Test-Path .\.venv\Scripts\python.exe)) { python -m venv .venv }
.\.venv\Scripts\python.exe -m pip install -r backend/requirements.txt
$env:DB_HOST = '127.0.0.1'
$env:DB_PORT = '3306'
$env:DB_NAME = 'online_shop'
$env:DB_USER = 'root'
$env:DB_PASSWORD = [System.Net.NetworkCredential]::new('', (Read-Host 'MariaDB password' -AsSecureString)).Password
.\.venv\Scripts\python.exe -m backend.create_admin 'your-admin@example.com'
.\.venv\Scripts\python.exe -m backend.create_customer 'test-customer@example.com'
.\.venv\Scripts\python.exe -m uvicorn backend.main:app --host 127.0.0.1 --port 8000
```

Replace the example emails with the account emails. Each command prompts
twice with hidden input. Public signup is disabled. Use a password of 12–256 characters.

Import [backend/product_image_chunks.sql](backend/product_image_chunks.sql)
into the **online_shop** database before running the API. New photos are stored
in chunks, and existing photos remain available.

Import [backend/orders.sql](backend/orders.sql) after `auth.sql`. It adds
publication and sale availability with defaults that preserve existing catalog
visibility for products in stock. It also creates orders and order items.
Reapply `backend/orders.sql` to add fulfillment status and demo Visa support to
an existing database. Checkout accepts any 16-digit dummy card number for its
simulation. Card details stay in the browser. The API records a simulated
payment with the order and inventory deduction in one transaction.
Customers can view order history and cancel their own new or preparing orders
from **My orders**. Admins can open **Order
Management** and move orders through preparation, delivery, and completion.
Cancelling a new or preparing order restores its inventory once.

Import [backend/product_options.sql](backend/product_options.sql) after `orders.sql`
before running the API. It adds product galleries, color photos, sizes, and
order-line selections. All options for a product share its stock quantity.
Then import [backend/product_localization.sql](backend/product_localization.sql)
for Arabic and English product descriptions and translated color names in orders.

In a second PowerShell window at the project root, run:

```powershell
flutter pub get
flutter run -d chrome --web-hostname=localhost --web-port=8081
```

Open [the shop](http://localhost:8081/). Sign in as the administrator and save
a product in **Product Management**. A new product appears in the customer
catalog when **Available for sale** is on and stock is positive.
Sign out, sign in as the test customer on the same page, and confirm the
product appears in the storefront. Refresh and confirm the session restores. The old
`/#/preview/product-management` link opens the storefront for customers.
The API docs are at [port 8000](http://127.0.0.1:8000/docs).

For local browser sessions, use the same hostname on both ports. Flutter
selects the matching local API host automatically. It accepts a
`PRODUCTS_API_URL` dart-define when a different API URL is needed.

## Delivery location picker

Open [the checkout preview](http://localhost:8081/#/preview/checkout), or open
checkout from the storefront cart. The map uses Flutter Map and
[OpenStreetMap tiles](https://operations.osmfoundation.org/policies/tiles/).
Submit a city or address search with Enter or the search button. The map
centers on the first match and offers any other matches above the address row.
Pan, zoom, or tap the map to move the pin. The selected address or coordinates
appear in checkout after confirmation, and reopening the picker restores the pin.
The address row's edit button and the checkout form both allow manual entry.

Address lookup uses [Photon](https://github.com/komoot/photon#demo-server).
The default public demo permits reasonable request volume and is best-effort.
Use `--dart-define=DELIVERY_GEOCODER_URL=https://your-photon-host` to point
the app at another Photon instance. No map API key or local config file is required.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
