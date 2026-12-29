# تقرير مقارنة Node.js مع Python

تمت المقارنة مع ملفات المشروع المحلية كما كانت عند بداية الإصلاح، بما فيها التعديلات غير المرفوعة إلى Git. بقيت ملفات Python وFlutter كما هي. لم يُشغّل أي خادم أو Postman ولم يُفتح اتصال بالقاعدة. لم يُنفّذ test_database.js لأن فيه عمليات كتابة. فُحصت صياغته فقط.

## الملفات وسبب كل تعديل

| الملف داخل backend_node | السبب |
|---|---|
| package.json | إضافة readline-sync لتشغيل واجهة إنشاء الحسابات |
| package-lock.json | تثبيت الإصدار 1.4.10 ومعلومات التحميل التي أضافها npm |
| account_cli.js | عدّ محارف كلمة المرور كما يفعل Python، بما فيها الرموز خارج نطاق UTF-16 الأساسي |
| auth.js | تصدير hashPassword، تصحيح معاملات UPDATE وربطها بالمستخدم المسجّل، إصلاح حلقة الصور ورسائل الخطأ ودقة وقت انتهاء الجلسة وتنظيف الاستيرادات |
| schemas/auth.schemas.js | توحيد طول كلمة المرور عند تسجيل الدخول والتغيير وتنظيف مسافات صورة الملف الشخصي |
| database.js | تصحيح وتصدير حجم الجزء 65536 بايت وإلغاء الرجوع التلقائي إلى root ومراجعة المنفذ والترميز والمهل وتنسيق التواريخ وعد الصفوف المطابقة |
| product_options.js | استيراد حجم الجزء الصحيح وتجميع صور المعرض والألوان بحسب slot حتى عند تكرار اسم الملف |
| main.js | إرجاع error.message وتوحيد أخطاء الصور والتصنيفات والمخزون وتوفر المنتج والتحقق من المصدر ومعرّفات المنتجات |
| schemas/schemas.js | قبول قيم النشر والتوفر التي يقبلها Python مع إبقاء PATCH صارماً، والتحقق من المعرّف العشري قبل الاستعلام |
| orders.js | الحفاظ على دقة الإجماليات وتنسيق تاريخ الطلب بدون تحويل المنطقة الزمنية والتحقق من معرّفات الطلبات |
| schemas/orders.schemas.js | توحيد صيغ UUID الشائعة قبل احتساب البصمة بما فيها الصيغة المختصرة والأحرف الكبيرة |

هذا التقرير ملف توثيق جديد. بقي create_admin.js وcreate_customer.js كما هما لأنهما يعتمدان على الدالة المشتركة التي أُصلحت.

## المسارات والصلاحيات

تطابقت 19 عملية عند مقارنة طريقة HTTP والمسار المسجل في Express مع OpenAPI المحلي لتطبيق FastAPI بعد توحيد أسماء معاملات المسار. راجعت الصلاحيات وحالات النجاح في الكود. لم تُرسل طلبات HTTP.

| المجموعة | العمليات | الوصول وحالة النجاح |
|---|---|---|
| الجلسات | POST /auth/login وPOST /auth/logout | 204، تسجيل الخروج يقبل غياب الجلسة |
| الحساب | GET /auth/me وGET /auth/profile وPUT /auth/profile | مستخدم مسجّل، 200 |
| كلمة المرور | POST /auth/password | مستخدم مسجّل، 204 مع إنهاء الجلسات |
| العرض | GET /categories وGET /products | عام، 200 مع فلترة المنتجات المنشورة المتاحة غير المحذوفة ذات المخزون الموجب |
| الإنشاء | POST /categories وPOST /products | مدير، 201 |
| الإدارة | GET /admin/products وPUT /products/{id} | مدير، 200 |
| التوفر والحذف | PATCH /products/{id}/availability وDELETE /products/{id} | مدير، 204 والحذف منطقي |
| طلبات العميل | POST /orders وGET /orders | عميل، 200 مع التحقق من دور صاحب الطلب وقصر العرض عليه |
| الإلغاء | PATCH /orders/{id}/cancel | العميل صاحب الطلب، 204 |
| إدارة الطلبات | GET /admin/orders وPATCH /admin/orders/{id} | مدير، 200 للعرض و204 للتحديث |

## التحقق المحلي

- نجح node --check على جميع ملفات JavaScript الاثني عشر الخاصة بالباك إند، ونجح npm ls --depth=0 وفحص git diff --check.
- تطابقت 3 بصمات request_hash و11 نتيجة variant_key مع Python، وشملت الاختبارات غياب الخيارات ووجود اللون أو المقاس أو الاثنين، وبيانات عربية ورموز Unicode وترتيب الأصناف والدفع التجريبي. لم تتطلب خوارزميات البصمة تغييرا. يستخدم الطلب JSON مضغوطاً بعد الترتيب وحذف القيم الفارغة من نوع null، بينما يستخدم مفتاح الخيار مسافة بعد الفاصلة ومصفوفة بايتات فارغة عند غياب الخيارين.
- تحققت كل نسخة من كلمة مرور اختبارية بصيغة scrypt-v1 ولّدتها الأخرى. اختلاف الملح العشوائي يجعل النص المخزن مختلفاً عند كل إنشاء. جرى فحص إنشاء الدورين باستبدال اتصال القاعدة ببديل في الذاكرة، دون إدخال تفاعلي حقيقي.
- نجحت محاكاة حفظ واسترجاع صورة الحساب وصورة المنتج والمعرض واللون بأجزاء متعددة، مع تكرار اسم الملف. نجحت محاكاة تعديل منتج دون استبدال المخزون الأحدث ورفض تعديل المخزون عند تعارض expected_stock.
- نجحت محاكاة رفض طلب المدير والتكرار ونقص المخزون، وخصم الكمية مرة واحدة عند إعادة الطلب، وتعارض مفتاح الطلب، ورفض انتقال حالة غير صالح، وإعادة المخزون مرة واحدة عند الإلغاء. فُحص تنسيق التاريخ والاحتفاظ بإجمالي أكبر من الحد الآمن لأرقام JavaScript.

## حدود التطابق

- لا يثبت الفحص المحلي صحة التنفيذ مع MariaDB أو التزامن الفعلي أو الكوكيز في المتصفح. يستخدم Node مجموعة اتصالات ووقت انتظار للمقبس، ويستخدم Python اتصالاً لكل عملية ومهل قراءة وكتابة منفصلة.
- تختلف بنية بعض تفاصيل أخطاء التحقق بين Zod وPydantic، وقد يختلف قبول المدخلات غير المعتادة مثل Base64 غير القياسي وحدود أطوال النصوص ذات الرموز المركبة ومقارنة حالة أحرف بعض اللغات. يستخدم Node حداً قدره 40 ميغابايت لجسم JSON ويعيد 400 عند تعذر تحليله، بينما يعيد FastAPI عادة 422. توثيق FastAPI التلقائي خارج عمليات المتجر.
- استخدم إصدار Node يدعم JSON.rawJSON للإجماليات الكبيرة. الفحص تم على Node v26.15.0. دقة وقت الجلسة في Node بالميلي ثانية وفي Python بالميكروثانية قبل تخزينها.

## التشغيل والتبديل في PowerShell

من جذر المشروع، اضبط نفس بيانات الاتصال في طرفية الخادم الذي تختاره. استخدم حساب MariaDB الموجود لديك.

```powershell
Set-Location C:\online_shop
$env:DB_HOST = '127.0.0.1'
$env:DB_PORT = '3306'
$env:DB_NAME = 'online_shop'
$env:DB_USER = Read-Host 'MariaDB user'
$env:DB_PASSWORD = [System.Net.NetworkCredential]::new('', (Read-Host 'MariaDB password' -AsSecureString)).Password
```

لتشغيل Node بعد تثبيت التبعيات، وهو ما تم في هذه النسخة، نفّذ الأمر التالي. عند إعداد نسخة جديدة استخدم npm.cmd --prefix backend_node ci أولاً.

```powershell
node .\backend_node\main.js
```

لتشغيل Python استخدم البيئة الموجودة. عند إعداد بيئة جديدة ثبّت backend/requirements.txt فيها أولاً.

```powershell
.\.venv\Scripts\python.exe -m uvicorn backend.main:app --host 127.0.0.1 --port 8000
```

في طرفية ثانية من جذر المشروع شغّل Flutter.

```powershell
flutter run -d chrome --web-hostname=localhost --web-port=8081
```

يحدد lib/core/network/api_config.dart العنوان من PRODUCTS_API_URL إن تم تمريره وقت البناء، وإلا يستخدم localhost على الويب عند فتحه بهذا الاسم و127.0.0.1 في الحالات الأخرى على المنفذ 8000. يستخدم العميل المشترك وواجهة المنتجات هذا الإعداد. أوقف الخادم الحالي باستخدام Ctrl+C وشغّل الآخر في نفس الطرفية، ثم حدّث الصفحة. لا حاجة لتعديل Flutter. لمحاكي Android يمكن استخدام الأمر التالي بدلاً من Chrome مع تعديل معرّف الجهاز عند الحاجة.

```powershell
flutter run -d emulator-5554 --dart-define=PRODUCTS_API_URL=http://10.0.2.2:8000
```

## الكود قبل وبعد

تبيّن علامة الطرح السطر السابق وعلامة الجمع السطر الجديد. الأسطر الأخرى تعرض السياق. المقارنة مع نسخة بداية المهمة حتى لا تختلط التعديلات بعمل سابق في المشروع.

### `account_cli.js`

```diff
--- before/account_cli.js
+++ after/account_cli.js
@@ -22,5 +22,5 @@
     }
 
-    if (credentials.password.length < MIN_PASSWORD_LENGTH) {
+    if (Array.from(credentials.password).length < MIN_PASSWORD_LENGTH) {
 
         throw new Error(
```

### `auth.js`

```diff
--- before/auth.js
+++ after/auth.js
@@ -11,10 +11,7 @@
     Credentials,
     User,
-    AccountSession,
-    ProfileFields,
     ProfileEdit,
     Profile,
     PasswordChange,
-    MIN_PASSWORD_LENGTH,
     MAX_PROFILE_IMAGE_BYTES
 } = require("./schemas/auth.schemas");
@@ -212,5 +209,5 @@
                     account.id,
                     expires.toISOString()
-                        .slice(0, 19)
+                        .slice(0, 23)
                         .replace("T", " ")
                 ]
@@ -257,10 +254,10 @@
 
 //
-function decodePhoto(value){
+function decodePhoto(value) {
 
     const photo = Buffer.from(value ,"base64");
 
-    if(photo.toString("base64") != value){
-        const error = new Error("Choose valid profile photo");
+    if(photo.toString("base64") !== value){
+        const error = new Error("Choose a valid profile photo");
         error.status = 422;
         throw error;
@@ -271,9 +268,9 @@
     const isWebP = photo.subarray(0, 4).toString() === "RIFF" && photo.subarray(8, 12).toString() === "WEBP";
 
-    const supportedFromat = isJPEG || isPNG || isWebP ;
-
-    if(!supportedFromat || photo.length > MAX_PROFILE_IMAGE_BYTES){
-
-        const error = new Error("Choose a PNG or JPEG , WebP photo Up to 2MB");
+    const supportedFormat = isJPEG || isPNG || isWebP ;
+
+    if (!supportedFormat || photo.length > MAX_PROFILE_IMAGE_BYTES) {
+
+        const error = new Error("Choose a JPEG, PNG or WebP photo up to 2 MB");
         error.status = 422;
         throw error;
@@ -316,5 +313,5 @@
                     [req.user.id]
                 );
-                //Get first user Profile from the guery array
+                //Get first user Profile from the query array
                 const profile = rows[0];
 
@@ -344,5 +341,5 @@
 });
 
-router.put("/profile", currentUser , async (req ,res, next) =>{
+router.put("/profile", currentUser, async (req, res, next) => {
 
     const result = ProfileEdit.safeParse(req.body);
@@ -350,5 +347,5 @@
     if(!result.success){
         return res.status(422).json({
-            detail :"Invaild profile edit"
+            detail: "Invalid credentials input"
         });
     }
@@ -361,8 +358,6 @@
             async (connection) => {
                 const updated = await connection.query(
-                    'UPDATE users SET full_name = ? , phone =?  where id = ?'
-                    [
-                        profile.full_name ,profile.phone ,profile.id
-                    ]
+                    "UPDATE users SET full_name = ?, phone = ? WHERE id = ?",
+                    [profile.full_name, profile.phone, req.user.id]
                 );
                 if(updated.affectedRows === 0){
@@ -379,5 +374,5 @@
 
                     let index = 0;
-                    for(let offset =0 ; offset < photo.lenght ; offset += IMAGE_CHUNK_BYTES){
+                    for (let offset = 0; offset < photo.length; offset += IMAGE_CHUNK_BYTES) {
                         const chunk = photo.subarray(offset, offset + IMAGE_CHUNK_BYTES);
                         await connection.query('INSERT INTO profile_image_chunks (user_id , chunk_index , data) VALUES (? , ? , ? )',
@@ -425,5 +420,5 @@
     if (!result.success) {
         return res.status(422).json({
-            detail: "Invalid password input"
+            detail: "Invalid credentials input"
         });
     }
@@ -541,4 +536,5 @@
 
 module.exports = {
+    hashPassword,
     router,
     currentUser,
```

### `database.js`

```diff
--- before/database.js
+++ after/database.js
@@ -1,14 +1,30 @@
 const mariadb = require("mariadb");
-const IMAGE_CHRUNK_BYTES =64 * 1024; // 64 KB
+const IMAGE_CHUNK_BYTES = 64 * 1024; // 64 KB
 
-// Create a database connection pool
-const pool = mariadb.createPool({
+const port = Number(process.env.DB_PORT ?? 3306);
+const configured = process.env.DB_USER && Number.isInteger(port) && port > 0 && port <= 65535;
+
+// Keep imports and CLI validation independent of a live database.
+const pool = configured ? mariadb.createPool({
     host: process.env.DB_HOST || "127.0.0.1",
-    port: Number(process.env.DB_PORT || 3306),
-    user: process.env.DB_USER || "root",
+    port,
+    user: process.env.DB_USER,
     password: process.env.DB_PASSWORD || "",
     database: process.env.DB_NAME || "online_shop",
+    charset: "utf8mb4",
+    foundRows: true,
+    dateStrings: true,
+    connectTimeout: 5000,
+    socketTimeout: 10000,
+    minimumIdle: 0,
     connectionLimit: 5
-});
+}) : {
+    async getConnection() {
+        const error = new Error("Shop database is unavailable");
+        error.status = 503;
+        throw error;
+    },
+    async end() {}
+};
 
 // Execute database operations inside a transaction
@@ -37,4 +53,5 @@
 // Export database functions
 module.exports = {
+    IMAGE_CHUNK_BYTES,
     pool,
     withTransaction
```

### `main.js`

```diff
--- before/main.js
+++ after/main.js
@@ -3,4 +3,5 @@
 const cors = require("cors");
 const {
+    parsePathId,
     CategoryInput,
     ProductInput,
@@ -30,4 +31,11 @@
 const app = express();
 
+function validationDetail(issues) {
+    if (issues.some(issue => ["image", "image_name"].includes(issue.path.at(-1)))) {
+        return "Choose a non-empty image with a filename up to 255 characters.";
+    }
+    return issues;
+}
+
 // Validate the origin of write requests
 app.use((req, res, next) => {
@@ -44,9 +52,9 @@
     if (
         writeMethods.includes(req.method) &&
-        origin &&
+        origin !== undefined &&
         !LOCAL_ORIGINS.includes(origin)
     ) {
         return res.status(403).json({
-            detail: "Origin not allowed"
+            detail: "Origin is not allowed"
         });
     }
@@ -188,5 +196,5 @@
 
             const categoryError = new Error(
-                "Choose a valid category"
+                "Choose an existing category."
             );
 
@@ -284,5 +292,5 @@
 
                     const error = new Error(
-                        "Stock has changed. Refresh and try again."
+                        "Stock changed. Reopen the product before editing stock."
                     );
 
@@ -453,5 +461,5 @@
 
             return res.status(409).json({
-                detail: "Category already exists"
+                detail: "A category already uses that Arabic or English name."
             });
         }
@@ -528,5 +536,5 @@
 
             return res.status(422).json({
-                detail: result.error.issues
+                detail: validationDetail(result.error.issues)
             });
         }
@@ -557,10 +565,7 @@
     async (req, res, next) => {
 
-        const productId = Number(req.params.id);
-
-        if (
-            !Number.isSafeInteger(productId) ||
-            productId <= 0
-        ) {
+        const productId = parsePathId(req.params.id);
+
+        if (!Number.isSafeInteger(productId)) {
 
             return res.status(422).json({
@@ -574,5 +579,5 @@
 
             return res.status(422).json({
-                detail: result.error.issues
+                detail: validationDetail(result.error.issues)
             });
         }
@@ -603,10 +608,7 @@
     async (req, res, next) => {
 
-        const productId = Number(req.params.id);
-
-        if (
-            !Number.isSafeInteger(productId) ||
-            productId <= 0
-        ) {
+        const productId = parsePathId(req.params.id);
+
+        if (!Number.isSafeInteger(productId)) {
 
             return res.status(422).json({
@@ -620,5 +622,5 @@
 
             return res.status(422).json({
-                detail: result.error.issues
+                detail: validationDetail(result.error.issues)
             });
         }
@@ -641,5 +643,5 @@
 
                     const error = new Error(
-                        "Product not found"
+                        "Published product not found"
                     );
 
@@ -677,10 +679,7 @@
     async (req, res, next) => {
 
-        const productId = Number(req.params.id);
-
-        if (
-            !Number.isSafeInteger(productId) ||
-            productId <= 0
-        ) {
+        const productId = parsePathId(req.params.id);
+
+        if (!Number.isSafeInteger(productId)) {
 
             return res.status(422).json({
@@ -761,10 +760,10 @@
 
     if (
-        [400, 401, 403, 404, 409, 413, 422]
+        [400, 401, 403, 404, 409, 413, 422, 503]
             .includes(error.status)
     ) {
 
         return res.status(error.status).json({
-            detail: error.detail ?? error.massage
+            detail: error.detail ?? error.message
         });
     }
```

### `orders.js`

```diff
--- before/orders.js
+++ after/orders.js
@@ -2,4 +2,5 @@
 const { createHash } = require("node:crypto");
 
+const { parsePathId } = require("./schemas/schemas");
 const { withTransaction } = require("./database");
 
@@ -164,4 +165,12 @@
 
 // ==================== Place Order ====================
+
+function orderTotal(value) {
+    const total = BigInt(value);
+    // Preserve large totals as exact JSON integers.
+    return total > BigInt(Number.MAX_SAFE_INTEGER)
+        ? JSON.rawJSON(total.toString())
+        : Number(total);
+}
 
 async function placeOrder(order, user) {
@@ -237,5 +246,5 @@
             return {
                 id: Number(saved.id),
-                total_minor: Number(saved.total_minor),
+                total_minor: orderTotal(saved.total_minor),
                 payment_status: saved.payment_status
             };
@@ -354,12 +363,4 @@
                 BigInt(product.price_minor) *
                 BigInt(item.quantity);
-        }
-
-        if (total > BigInt(Number.MAX_SAFE_INTEGER)) {
-
-            throw orderError(
-                422,
-                "Order total exceeds supported range"
-            );
         }
 
@@ -459,5 +460,5 @@
         return {
             id: Number(orderId),
-            total_minor: Number(total),
+            total_minor: orderTotal(total),
             payment_status: paymentStatus
         };
@@ -505,6 +506,7 @@
         const orders = rows.map(order => ({
             ...order,
+            created_at: order.created_at.replace(" ", "T"),
             id: Number(order.id),
-            total_minor: Number(order.total_minor),
+            total_minor: orderTotal(order.total_minor),
             items: []
         }));
@@ -767,7 +769,7 @@
     async (req, res, next) => {
 
-        const orderId = Number(req.params.orderId);
-
-        if (!Number.isSafeInteger(orderId) || orderId <= 0) {
+        const orderId = parsePathId(req.params.orderId);
+
+        if (!Number.isSafeInteger(orderId)) {
 
             return res.status(422).json({
@@ -809,7 +811,7 @@
     async (req, res, next) => {
 
-        const orderId = Number(req.params.orderId);
-
-        if (!Number.isSafeInteger(orderId) || orderId <= 0) {
+        const orderId = parsePathId(req.params.orderId);
+
+        if (!Number.isSafeInteger(orderId)) {
 
             return res.status(422).json({
```

### `package-lock.json`

```diff
--- before/package-lock.json
+++ after/package-lock.json
@@ -14,4 +14,5 @@
         "express": "^5.3.0",
         "mariadb": "^3.5.6",
+        "readline-sync": "^1.4.10",
         "zod": "^4.6.7"
       }
@@ -753,4 +754,13 @@
       }
     },
+    "node_modules/readline-sync": {
+      "version": "1.4.10",
+      "resolved": "https://registry.npmjs.org/readline-sync/-/readline-sync-1.4.10.tgz",
+      "integrity": "sha512-gNva8/6UAe8QYepIQH/jQ2qn91Qj0B9sYjMBBs3QOB8F2CXcKgLxQaJRP76sWVRQt+QU+8fAkCbCvjjMFu7Ycw==",
+      "license": "MIT",
+      "engines": {
+        "node": ">= 0.8.0"
+      }
+    },
     "node_modules/router": {
       "version": "2.3.0",
```

### `package.json`

```diff
--- before/package.json
+++ after/package.json
@@ -16,4 +16,5 @@
     "express": "^5.3.0",
     "mariadb": "^3.5.6",
+    "readline-sync": "^1.4.10",
     "zod": "^4.6.7"
   }
```

### `product_options.js`

```diff
--- before/product_options.js
+++ after/product_options.js
@@ -1,4 +1,4 @@
 const { z } = require("zod");
-const { IMAGE_CHRUNK_BYTES } = require("./database");
+const { IMAGE_CHUNK_BYTES } = require("./database");
 
 // Define product options limits
@@ -142,7 +142,7 @@
 // Reconstruct the photos from the chunks and encode them in Base64
     for(const photo of photos) {
-        const imageChruncks = chunks.get(photo.image_name) || [];
-
-        photo.image = Buffer.concat(imageChruncks).toString("base64");
+        const imageChunks = chunks.get(photo.slot) || [];
+
+        photo.image = Buffer.concat(imageChunks).toString("base64");
 
         delete photo.slot;
```

### `schemas/auth.schemas.js`

```diff
--- before/schemas/auth.schemas.js
+++ after/schemas/auth.schemas.js
@@ -2,4 +2,7 @@
 
 const MIN_PASSWORD_LENGTH = 12;
+
+// Python counts Unicode code points, not UTF-16 code units.
+const password = z.string().min(1).refine(value => Array.from(value).length <= 256);
 const MAX_PROFILE_IMAGE_BYTES = 2 * 1024 * 1024;
 
@@ -15,7 +18,5 @@
         ),
 
-    password: z.string()
-        .min(1)
-        .max(256)
+    password
 });
 
@@ -40,5 +41,5 @@
 // Validate profile updates
 const ProfileEdit = ProfileFields.extend({
-    photo: z.string()
+    photo: z.string().trim()
         .max(4 * Math.ceil(MAX_PROFILE_IMAGE_BYTES / 3))
         .nullable()
@@ -54,8 +55,6 @@
 // Validate password change requests
 const PasswordChange = z.strictObject({
-    current_password: z.string().min(1).max(256),
-    new_password: z.string()
-        .min(MIN_PASSWORD_LENGTH)
-        .max(256)
+    current_password: password,
+    new_password: password.refine(value => Array.from(value).length >= MIN_PASSWORD_LENGTH)
 });
 
```

### `schemas/orders.schemas.js`

```diff
--- before/schemas/orders.schemas.js
+++ after/schemas/orders.schemas.js
@@ -31,7 +31,9 @@
 const OrderInput = z.strictObject({
 
-    request_key: z.uuid().transform(
-        value => value.toLowerCase()
-    ),
+    request_key: z.string().transform(value => {
+        const hex = value.replace(/^urn:uuid:/i, "").replace(/^\{(.*)\}$/, "$1");
+        return hex.replace(/^([a-f0-9]{8})([a-f0-9]{4})([a-f0-9]{4})([a-f0-9]{4})([a-f0-9]{12})$/i,
+            "$1-$2-$3-$4-$5").toLowerCase();
+    }).pipe(z.guid()),
 
     items: z.array(OrderItem).min(1).max(100),
```

### `schemas/schemas.js`

```diff
--- before/schemas/schemas.js
+++ after/schemas/schemas.js
@@ -3,4 +3,10 @@
 
 // Define a schema for the Name field
+// Reject non-decimal forms such as "1e2" before selecting a row.
+function parsePathId(value) {
+    const decimal = value.trim();
+    return /^[+-]?\d+(?:\.0+)?$/.test(decimal) ? Number(decimal) : NaN;
+}
+
 const Name = z.string().trim().min(1).max(255);
 
@@ -17,4 +23,11 @@
 
 // Define the product input schema
+// Product creation and editing allow Pydantic's boolean inputs.
+const productFlag = z.preprocess(value => {
+    if (value === 1 || (typeof value === "string" && /^(1|yes|true|on|y|t)$/i.test(value))) return true;
+    if (value === 0 || (typeof value === "string" && /^(0|no|false|off|n|f)$/i.test(value))) return false;
+    return value;
+}, z.boolean());
+
 const ProductInput = z.strictObject({
     ar: Name,
@@ -33,7 +46,7 @@
     expected_stock: z.number().int().min(0).max(999_999_999).nullable().default(null),
 
-    published: z.boolean().default(true),
+    published: productFlag.default(true),
 
-    available_for_sale: z.boolean().default(true),
+    available_for_sale: productFlag.default(true),
 
     category: z.string().min(1).max(36).regex(/^[a-z0-9-]+$/),
@@ -68,4 +81,4 @@
 });
 
-module.exports = { CategoryInput, Category, ProductInput, Product, ProductAvailability };
+module.exports = { parsePathId, CategoryInput, Category, ProductInput, Product, ProductAvailability };
 
```
