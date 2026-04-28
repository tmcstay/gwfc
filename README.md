# GWFC

Next.js 14 project scaffolded with:

- App Router
- TypeScript
- Tailwind CSS
- shadcn/ui
- Supabase (`@supabase/supabase-js` and `@supabase/ssr`)

## Prerequisites

- Node.js 18.17+ (Node.js 20+ recommended)
- npm

## Setup

1. Install dependencies:

```bash
npm install
```

2. Create your local environment file from the example:

```bash
cp .env.local.example .env.local
```

On Windows PowerShell, use:

```powershell
Copy-Item .env.local.example .env.local
```

3. Fill in the values in `.env.local`:

- `NEXT_PUBLIC_SUPABASE_URL`
- `NEXT_PUBLIC_SUPABASE_ANON_KEY`
- `SUPABASE_SERVICE_ROLE_KEY`

4. Start the development server:

```bash
npm run dev
```

Open `http://localhost:3000` in your browser.

## Supabase App Wiring

Supabase is now wired for Next.js App Router with SSR support:

- `lib/supabase/client.ts` (browser client)
- `lib/supabase/server.ts` (server client)
- `lib/supabase/admin.ts` (service role client, server-only)
- `lib/supabase/middleware.ts` (session refresh helper)
- `middleware.ts` (global middleware hook)

To verify wiring:

1. Run `npm run dev`.
2. Open the home page.
3. Confirm the connection status panel renders and shows your current auth user state.

## Auth Setup (Supabase Dashboard)

Configure these once in Supabase:

1. Go to Authentication > URL Configuration.
2. Set Site URL to `http://localhost:3000`.
3. Add Redirect URL: `http://localhost:3000/auth/callback`.
4. Ensure Email provider is enabled in Authentication > Providers.

This project now includes:

- `POST` auth via server actions in `app/auth/actions.ts`
- Email confirmation callback route at `app/auth/callback/route.ts`
- Auto profile creation trigger migration `supabase/migrations/002_auth_profile_trigger.sql`

## Supabase Migration File

The initial migration placeholder exists at:

- `supabase/migrations/001_initial_schema.sql`

Paste your schema SQL there when ready.
