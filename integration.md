# Razorpay & SuperAdmin Plans Integration Guide (`llms.txt`)

## 1. About `llms.txt`

`llms.txt` at the repository root is Razorpay's official documentation index for AI/developer tooling. The relevant documentation branches for eKlAVYA are:

- **India Payment Gateway (Web, Android, Flutter, Server):** `https://razorpay.com/docs/_llms/india/payments/payment-gateway.txt`
- **India Payments & Subscriptions:** `https://razorpay.com/docs/_llms/india/payments.txt`
- **India API Reference (Orders, Payments, Signatures):** `https://razorpay.com/docs/_llms/india/api-reference.txt`

---

## 2. Where Razorpay & Plans Are Integrated in eKlAVYA

### Backend (`Backend/`)
- **Razorpay SDK Client:** `Backend/services/razorpay_client.py` (reads `RAZORPAY_KEY_ID` and `RAZORPAY_KEY_SECRET` from environment)
- **Payment & Signature Verification Service:** `Backend/services/payment_service.py`
- **Plan Catalog:** `Backend/data/subscription_plans.json`
- **Public Payment & Subscription APIs (`Backend/routers/payment_router.py`):**
  - `GET /api/payment/plans` — returns active subscription plans (`free`, `premium_monthly`, `premium_yearly`)
  - `GET /api/payment/checkout-config` — returns `{"checkout_enabled": true|false}` depending on whether valid `RAZORPAY_KEY_ID` / `RAZORPAY_KEY_SECRET` are configured
  - `POST /api/payment/create-order` — creates a Razorpay order on the server
  - `POST /api/payment/verify` — verifies Razorpay payment signature and activates subscription
  - `GET /api/payment/subscription/{parent_id}` — returns current subscription status
  - `POST /api/payment/cancel/{parent_id}` — cancels active subscription

### Android App (`Android_App/lib/features/payment/`)
- **Razorpay Flutter SDK Wrapper:** `Android_App/lib/features/payment/data/datasources/razorpay_gateway.dart` (`RazorpayGatewayImpl` using `razorpay_flutter`)
- **API Data Source & Repository:**
  - `Android_App/lib/features/payment/data/datasources/payment_remote_data_source.dart`
  - `Android_App/lib/features/payment/data/repositories/payment_repository_impl.dart`
- **State & UI:**
  - `Android_App/lib/features/payment/presentation/controllers/payment_controller.dart`
  - `Android_App/lib/features/payment/presentation/pages/subscription_page.dart`
  - `Android_App/lib/features/payment/presentation/pages/parent_billing_page.dart`
  - `Android_App/lib/features/payment/presentation/widgets/razorpay_checkout_sheet.dart`
  - `Android_App/lib/features/payment/presentation/widgets/student_upgrade_sheet.dart`

### Web Frontend (`Frontend_Website/src/`)
- **Checkout Script Loader:** `Frontend_Website/src/lib/razorpay.ts` (loads `https://checkout.razorpay.com/v1/checkout.js`)
- **Subscription & Checkout UI:** `Frontend_Website/src/components/subscription/SubscriptionPlansPanel.tsx`

---

## 3. How to Change Plans Through SuperAdmin

SuperAdmin manages both **plan catalog pricing/availability** and **individual user subscriptions** from the SuperAdmin Portal (`Frontend_Website/src/superadmin/pages/SuperAdminSubscriptions.tsx`):

1. **Open SuperAdmin Portal:**
   - Navigate to `http://localhost:3000/superadmin` and sign in as SuperAdmin.
   - Open **Subscriptions & Plans**.

2. **Edit Plan Pricing, Discount, Badge, or Availability:**
   - Click **Edit** on any plan (`free`, `premium_monthly`, `premium_yearly`).
   - Update:
     - `price_inr` (plan price in INR)
     - `discount_percentage` / `discount_pct`
     - `badge` (e.g. `"Popular"`, `"Best Value"`)
     - `is_active` / `active` (enable/disable plan availability)
   - Submitting calls `PUT /api/superadmin/plans/{plan_id}` (`Backend/routers/superadmin_router.py`).
   - Full catalog (including inactive plans and overrides) is loaded via `GET /api/superadmin/plans/manage`.

3. **Change a Specific Parent/Student Plan (`grant_premium` / `revoke_premium`):**
   - In the Subscriptions list (`GET /api/superadmin/subscriptions`), select the user and trigger **Grant Premium** or **Revoke Premium**.
   - This calls `POST /api/superadmin/users/action` with `grant_premium` or `revoke_premium`, immediately updating feature entitlements (such as `hermes_daily_summary`).

4. **Monitor Payments & Revenue:**
   - View totals, status counts, and recent transactions via the Payments Report section (`GET /api/superadmin/payments/report`).

---

## 4. Steps to Integrate & Enable Live/Test Razorpay Checkout

### Step 1: Obtain Razorpay API Keys
1. Sign in to the [Razorpay Dashboard](https://dashboard.razorpay.com/).
2. Switch to **Test Mode** (for development) or **Live Mode** (for production).
3. Go to **Account & Settings → API Keys → Generate Key** and copy `Key ID` (`rzp_test_...` / `rzp_live_...`) and `Key Secret`.

### Step 2: Configure the Backend
1. Open `Backend/.env` and set valid credentials (never use placeholder values like `your_razorpay_key_id` or `rzp_test_demo`):
   ```env
   RAZORPAY_KEY_ID=rzp_test_xxxxxxxxxxxxx
   RAZORPAY_KEY_SECRET=xxxxxxxxxxxxxxxxxxxxxx
   ```
2. Restart the FastAPI backend:
   ```bash
   ./run.sh backend
   ```
3. Confirm checkout is enabled:
   ```bash
   curl http://192.168.1.10:8000/api/payment/checkout-config
   # Expected: {"checkout_enabled":true}
   ```

### Step 3: Build & Run the Web and Android Clients
- **Web (`Frontend_Website`):**
  - `SubscriptionPlansPanel.tsx` automatically checks `GET /api/payment/checkout-config`, loads `https://checkout.razorpay.com/v1/checkout.js` via `src/lib/razorpay.ts`, creates an order (`POST /api/payment/create-order`), opens Razorpay Checkout, and verifies the payment (`POST /api/payment/verify`).
- **Android (`Android_App`):**
  - `RazorpayGatewayImpl` uses the `keyId` returned by the order (and/or `--dart-define=RAZORPAY_KEY_ID=...`). Notice `RazorpayGatewayImpl` blocks placeholder keys (`rzp_test_demo`) intentionally.
  - Build the phone debug APK with your backend URL (and optional `RAZORPAY_KEY_ID`):
    ```bash
    cd Android_App
    flutter build apk --debug \
      --dart-define=EKLAVYA_BASE_URL=http://192.168.1.10:8000 \
      --dart-define=RAZORPAY_KEY_ID=rzp_test_xxxxxxxxxxxxx
    ```

### Step 4: Verify End-to-End Payment Flow
1. Open **Subscription / Billing** in the Web or Android app (`GET /api/payment/plans` loads active plans).
2. Select a paid plan → app calls `POST /api/payment/create-order`.
3. Complete checkout in Razorpay test modal (UPI / Card test mode).
4. App calls `POST /api/payment/verify` with `razorpay_payment_id`, `razorpay_order_id`, and `razorpay_signature`.
5. Confirm `GET /api/payment/subscription/{parent_id}` returns active premium status and SuperAdmin `GET /api/superadmin/payments/report` logs the transaction.
