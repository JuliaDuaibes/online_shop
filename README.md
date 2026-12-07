# Online Shop

## Project overview

Online Shop is an Arabic and English storefront. Customers can browse products,
choose colors and sizes, manage their cart, place orders through a demo
checkout, and track order status. Admins manage categories, products, prices,
stock, sale availability, and order fulfillment.

Flutter runs the storefront and admin screens. FastAPI serves the API, and
MariaDB stores the catalog, accounts, sessions, and orders.

## Prerequisites

On Windows, install the following tools and run the commands from the
`online_shop` repository root in PowerShell.

- Git. Clone the repository so you have the commit history used in the database
  setup.
- Flutter 3.47.0 or newer, with Dart 3.13.x or a later Dart 3 release. Add
  Flutter's `bin` folder to your PATH.
- Google Chrome for the web app.
- Python 3.12 and pip.
- MariaDB Server and its command-line client. The client may be named
  `mariadb.exe` or `mysql.exe`.

### Additional requirements for Android

- Android Studio with the Android SDK, SDK Platform-Tools, SDK Command-line
  Tools, and Android Emulator. Install the SDK Platform and NDK requested by
  your Flutter SDK when building the project.
- A JDK compatible with the project's Android Gradle setup. The Android app
  targets Java and Kotlin 17.
- An Android virtual device with a system image at API level 24 or higher and
  hardware virtualization enabled on your Windows machine.

## Database setup

1. Start MariaDB. These examples use `127.0.0.1` on port `3306` and the local
   MariaDB account `root`. Replace them with your own connection details if
   needed.
2. The current checkout needs a schema from Git history. In PowerShell, extract
   the original `backend` SQL scripts from commit `898507a` into a temporary
   folder and start the MariaDB client from that folder.

   ~~~powershell
   $schemaDir = Join-Path $env:TEMP ('online-shop-schema-' + [guid]::NewGuid())
   $schemaZip = "$schemaDir.zip"
   git archive --format=zip --output="$schemaZip" 898507a -- backend
   Expand-Archive -LiteralPath $schemaZip -DestinationPath $schemaDir

   Push-Location $schemaDir
   mariadb --protocol=tcp --host=127.0.0.1 --port=3306 --user=root --password --default-character-set=utf8mb4 --abort-source-on-error
   Pop-Location
   ~~~

   If your installation provides `mysql.exe`, replace `mariadb` with `mysql` or
   use the full path to the client executable. Enter your MariaDB password when
   prompted. Press Enter if the local account has a blank password.

3. At the MariaDB prompt, create the database and import the files in this order.
   Confirm that each import succeeds before moving to the next one.

   ~~~sql
   CREATE DATABASE IF NOT EXISTS online_shop
     CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
   USE online_shop;
   SOURCE backend/products.sql;
   SOURCE backend/categories.sql;
   SOURCE backend/auth.sql;
   SOURCE backend/product_image_chunks.sql;
   SOURCE backend/orders.sql;
   SOURCE backend/product_options.sql;
   SOURCE backend/product_localization.sql;
   SHOW TABLES;
   \q
   ~~~

   The products script also adds sample products. If you use phpMyAdmin,
   create and select `online_shop`, then import the extracted files in the same
   order.

## Backend setup

1. From the project root in PowerShell, create the virtual environment, install
   the dependencies, and set the database connection for this terminal.

   ~~~powershell
   python -m venv .venv
   .\.venv\Scripts\python.exe -m pip install -r backend/requirements.txt

   $env:DB_HOST = '127.0.0.1'
   $env:DB_PORT = '3306'
   $env:DB_NAME = 'online_shop'
   $env:DB_USER = 'root'
   $env:DB_PASSWORD = [System.Net.NetworkCredential]::new('', (Read-Host 'MariaDB password' -AsSecureString)).Password
   ~~~

2. In the same terminal, create a demo customer and, if you want to try the
   dashboard, a demo admin. Each command asks you to enter and confirm a
   password of 12 to 256 characters. The email addresses below are examples.

   ~~~powershell
   .\.venv\Scripts\python.exe -m backend.create_customer 'customer@example.com'
   .\.venv\Scripts\python.exe -m backend.create_admin 'admin@example.com'
   ~~~

3. Start Uvicorn and leave this terminal open.

   ~~~powershell
   .\.venv\Scripts\python.exe -m uvicorn backend.main:app --host 127.0.0.1 --port 8000
   ~~~

4. Open the API docs to confirm FastAPI is running. In the docs, try
   `GET /products` and check for a `200` response with the sample catalog to
   confirm the database connection. [Open API docs](http://localhost:8000/docs).

## Run the Flutter app

### Chrome

1. Open a second PowerShell window in the project root and run the app.

   ~~~powershell
   flutter pub get
   flutter run -d chrome --web-hostname=localhost --web-port=8081
   ~~~

2. Sign in with one of the demo accounts. [Open the shop](http://localhost:8081/).

Flutter selects `http://localhost:8000` automatically when the page uses
`localhost`. Keep the same hostname on both ports so the browser can send the
session cookie. To pass the base URL explicitly, run:

~~~powershell
flutter run -d chrome --web-hostname=localhost --web-port=8081 --dart-define=PRODUCTS_API_URL=http://localhost:8000
~~~

### Android Emulator

1. Run `flutter doctor --android-licenses` to accept the Android SDK licenses.
   Run `flutter doctor` to check your Android setup.
2. Start an emulator in Android Studio's **Device Manager**.
3. In PowerShell at the project root, get the dependencies and list the devices.

   ~~~powershell
   flutter pub get
   flutter devices
   ~~~

4. Copy your emulator's device ID into the command below. Here, `emulator-5554`
   is an example. Keep the Windows backend running from the previous section.

   ~~~powershell
   flutter run -d emulator-5554 --dart-define=PRODUCTS_API_URL=http://10.0.2.2:8000
   ~~~

Inside the emulator, `localhost` points to the emulator itself. The address
`10.0.2.2` reaches the Windows host's loopback interface, so the same Uvicorn
command works for both Chrome and the emulator.
[Android Emulator networking](https://developer.android.com/studio/run/emulator-networking-address).

## Project structure and storage

~~~text
online_shop/
├── android/             Android app and Gradle configuration
├── assets/              Translations, fonts, and images
├── backend/             FastAPI routes, database access, and account scripts
├── docs/screenshots/    App screenshots
├── lib/
│   ├── main.dart        Flutter entry point
│   ├── app/             App setup and navigation
│   ├── core/network/    API URL and session clients
│   ├── features/        Catalog, cart, checkout, orders, accounts, and admin
│   └── shared/         Localization, themes, utilities, and widgets
├── test/                Flutter tests
└── web/                 Web entry page and assets
~~~

In Chrome, the browser stores and sends the API's HttpOnly session cookie,
while on Android the app saves the session token with `flutter_secure_storage`
and sends it as a cookie to the API. On both platforms, `SharedPreferences` saves
the cart and any pending order locally for each customer and API URL.

## Screenshots

The screenshots show the English interface with sample catalog data.

<img src="docs/screenshots/storefront.png" alt="Storefront" width="320"> <img src="docs/screenshots/checkout.png" alt="Checkout" width="320">

<img src="docs/screenshots/product-management.png" alt="Product management" width="320"> <img src="docs/screenshots/sign-in.png" alt="Sign in" width="320">

## Tests

Run the Flutter tests from the project root.

~~~powershell
flutter test
~~~
