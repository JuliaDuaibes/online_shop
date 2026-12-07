# Online Shop

A bilingual Flutter storefront with a FastAPI backend and a MariaDB database.
Customers can browse products in Arabic or English, select colors and sizes,
manage their cart, and track orders. Admins can manage the catalog, stock,
availability, and order fulfillment.

## Screenshots

The screenshots show the Arabic interface with sample catalog data.

### Customer storefront

![Arabic storefront with a searchable product catalog and category filters](docs/screenshots/storefront.png)

### Checkout

![Arabic checkout with delivery details and an order summary](docs/screenshots/checkout.png)

### Product management

![Arabic admin dashboard with product stock, prices, and sale availability](docs/screenshots/product-management.png)

### Sign in

![Arabic sign-in page for customer and administrator accounts](docs/screenshots/sign-in.png)

## MariaDB catalog and authentication

Use an existing **online_shop** MariaDB database with the schema already
installed. To set up a new database, restore the schema from an existing
database or backup before running the API.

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

New photos are stored in chunks, and existing photos remain available.

Checkout accepts any 16-digit dummy card number for its
simulation. Card details stay in the browser. The API records a simulated
payment with the order and inventory deduction in one transaction.
Customers can view order history and cancel their own new or preparing orders
from **My orders**. Admins can open **Order
Management** and move orders through preparation, delivery, and completion.
Cancelling a new or preparing order restores its inventory once.

All options for a product share its stock quantity.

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

## Tests

Run the Flutter widget tests from the project root.

~~~powershell
flutter test
~~~
