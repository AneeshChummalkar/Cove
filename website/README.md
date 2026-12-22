# Cove Website

The Cove website is the commercial, onboarding, account, usage, billing, download, help, and privacy surface around the desktop product.

## Website Purpose

- Downloading Cove
- Account management
- Device management
- Cloud sync
- Security settings
- Pricing, usage, and billing
- Documentation

## Pages

- Landing page
- Download page
- Account page
- Device management page
- Security page
- Pricing page
- Account and usage dashboard

## Current implementation boundary

The public product pages and an interactive account-dashboard preview are implemented. Public authentication, durable account/usage storage, billing-provider checkout, invoices, subscriptions, and a production waitlist are not connected. Keep those states labelled as previews until providers, credentials, storage, policies, and end-to-end tests are in place.

## Local Development

```bash
npm install
npm run dev
```
