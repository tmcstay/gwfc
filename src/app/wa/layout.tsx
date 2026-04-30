import { redirect } from 'next/navigation'
import Link from 'next/link'
import { createClient } from '@/lib/supabase/server'
import { signOut } from '@/app/auth/actions'

const WA_ALLOWED_ROLES = ['wa_user', 'superuser', 'admin', 'editor'] as const

export default async function WaLayout({ children }: { children: React.ReactNode }) {
  const supabase = createClient()
  const { data: { user } } = await supabase.auth.getUser()

  if (!user) {
    redirect('/login')
  }

  const { data: profile } = await supabase
    .from('profiles')
    .select('role, company_id, first_name')
    .eq('id', user.id)
    .single()

  if (!profile || !WA_ALLOWED_ROLES.includes(profile.role as typeof WA_ALLOWED_ROLES[number])) {
    redirect('/login')
  }

  const isSuperuser = profile.role === 'superuser'

  return (
    <div className="flex h-screen bg-gray-50">
      {/* Sidebar */}
      <aside className="w-60 bg-white border-r border-gray-200 flex flex-col shrink-0">
        <div className="px-5 py-5 border-b border-gray-100">
          <p className="text-xs font-semibold text-gray-400 uppercase tracking-wider mb-0.5">GWFC</p>
          <h1 className="text-base font-bold text-gray-900">Water Authority</h1>
        </div>

        <nav className="flex-1 px-3 py-4 space-y-0.5">
          <Link
            href="/wa/wa-codes"
            className="flex items-center gap-2.5 px-3 py-2 rounded-lg text-sm font-medium text-gray-700 hover:bg-gray-100 transition"
          >
            <svg className="w-4 h-4 text-gray-500 shrink-0" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={2}>
              <path strokeLinecap="round" strokeLinejoin="round" d="M4 6h16M4 10h16M4 14h8M4 18h8" />
            </svg>
            WA Codes
          </Link>

          <Link
            href="/products"
            className="flex items-center gap-2.5 px-3 py-2 rounded-lg text-sm font-medium text-gray-700 hover:bg-gray-100 transition"
          >
            <svg className="w-4 h-4 text-gray-500 shrink-0" fill="none" viewBox="0 0 24 24" stroke="currentColor" strokeWidth={2}>
              <path strokeLinecap="round" strokeLinejoin="round" d="M20 7l-8-4-8 4m16 0l-8 4m8-4v10l-8 4m0-10L4 7m8 4v10" />
            </svg>
            Product Catalogue
          </Link>
        </nav>

        <div className="px-4 py-4 border-t border-gray-100">
          <div className="mb-3">
            <p className="text-xs font-medium text-gray-500">
              {profile.first_name ?? user.email}
            </p>
            {isSuperuser && (
              <span className="inline-flex items-center px-1.5 py-0.5 rounded text-xs font-medium bg-amber-100 text-amber-800 mt-1">
                Superuser
              </span>
            )}
          </div>
          <form action={signOut}>
            <button
              type="submit"
              className="w-full px-3 py-1.5 text-xs font-medium text-gray-600 hover:text-gray-900 border border-gray-200 rounded-lg hover:bg-gray-50 transition text-left"
            >
              Sign Out
            </button>
          </form>
        </div>
      </aside>

      {/* Main content */}
      <main className="flex-1 overflow-auto">
        {children}
      </main>
    </div>
  )
}
