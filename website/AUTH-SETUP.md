# Cove email authentication

The sign-in page uses Supabase Auth HTTP endpoints for email OTP, server-verified identity, and sign-out. This initial integration keeps the access token in memory only; reloading requires signing in again. It never creates a local pretend account.

1. Create or choose a Supabase project. Enable Email under Authentication providers.
2. Set the project URL and publishable key in `.env.local` using `.env.example`. Never use a secret/service-role key.
3. Under Authentication email templates, change the Magic Link template to show `{{ .Token }}` so this form receives an email code rather than a link. Configure production SMTP before launch.
4. Rebuild the static website after setting the public configuration.
5. Verify with a real email: request a code, reject an invalid code, verify a valid code, reload to confirm reauthentication is required, then sign out. Check expired-code handling and provider rate limits.

The supplied Supabase project URL and publishable key are configured in `.env.local`; real email delivery and authentication have not been tested. The page disables submissions when public configuration is missing.

References: https://supabase.com/docs/reference/javascript/auth-signinwithotp and https://supabase.com/docs/reference/javascript/auth-verifyotp
