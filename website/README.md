# Cove website

Next.js website for Cove. Run `npm ci`, then `npm run dev`. Production builds use `npm run build` and export to `out/`.

## Vercel

Set the project Root Directory to `website`, Framework Preset to Next.js, and Output Directory to `out`. Set NEXT_PUBLIC_SUPABASE_URL and NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY in the Vercel environment before building. Do not use service-role keys or OAuth client secrets in the website.

Add the production /signin/ URL to the Supabase authentication redirect allowlist. Provider callbacks continue to point to the Supabase /auth/v1/callback endpoint.
