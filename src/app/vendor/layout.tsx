import Link from 'next/link'
import { signOut } from '@/app/auth/actions'

export default async function VendorLayout({
  children,
}: {
  children: React.ReactNode
}) {

  return (
    <div className="flex h-screen">
      {/* Sidebar */}
      <aside className="w-64 bg-gray-900 text-white flex flex-col">
        <div className="p-6 border-b border-gray-800">
          <h1 className="text-xl font-bold">GWFC Vendor</h1>
        </div>

        <nav className="flex-1 p-4 space-y-2">
          <Link
            href="/vendor/dashboard"
            className="block px-4 py-2 rounded-lg hover:bg-gray-800"
          >
            Dashboard
          </Link>
          <Link
            href="/vendor/products"
            className="block px-4 py-2 rounded-lg hover:bg-gray-800"
          >
            Products
          </Link>
          <Link
            href="/vendor/pricing"
            className="block px-4 py-2 rounded-lg hover:bg-gray-800"
          >
            Pricing
          </Link>
        </nav>

        <div className="p-4 border-t border-gray-800">
          <p className="text-sm text-gray-400 mb-3">Vendor Portal</p>
          <form action={signOut}>
            <button
              type="submit"
              className="w-full px-4 py-2 text-sm text-gray-300 hover:bg-gray-800 rounded-lg transition"
            >
              Sign Out
            </button>
          </form>
        </div>
      </aside>

      {/* Main content */}
      <main className="flex-1 overflow-auto bg-gray-50">
        {children}
      </main>
    </div>
  )
}
