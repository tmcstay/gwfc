export type Database = {
  public: {
    Tables: {
      profiles: {
        Row: {
          id: string
          created_at: string
          updated_at: string
          company_id: string | null
          role: 'superuser' | 'admin' | 'editor' | 'vendor' | 'wa_user' | 'customer'
          first_name: string | null
          last_name: string | null
          phone: string | null
          is_active: boolean
        }
        Insert: {
          id: string
          created_at?: string
          updated_at?: string
          company_id?: string | null
          role?: 'superuser' | 'admin' | 'editor' | 'vendor' | 'wa_user' | 'customer'
          first_name?: string | null
          last_name?: string | null
          phone?: string | null
          is_active?: boolean
        }
        Update: {
          id?: string
          created_at?: string
          updated_at?: string
          company_id?: string | null
          role?: 'superuser' | 'admin' | 'editor' | 'vendor' | 'wa_user' | 'customer'
          first_name?: string | null
          last_name?: string | null
          phone?: string | null
          is_active?: boolean
        }
      }
      companies: {
        Row: {
          id: string
          created_at: string
          updated_at: string
          company_name: string
          co_short_name: string | null
          company_types: ('vendor' | 'customer' | 'water_authority')[] | null
          domain: string | null
          email: string | null
          phone: string | null
          index: number | null
          address_line1: string | null
          address_line2: string | null
          city: string | null
          state: string | null
          postcode: string | null
          country: string | null
          latitude: number | null
          longitude: number | null
          logo_color_url: string | null
          logo_white_url: string | null
        }
        Insert: {
          id?: string
          created_at?: string
          updated_at?: string
          company_name: string
          co_short_name?: string | null
          company_types?: ('vendor' | 'customer' | 'water_authority')[] | null
          domain?: string | null
          email?: string | null
          phone?: string | null
          index?: number | null
          address_line1?: string | null
          address_line2?: string | null
          city?: string | null
          state?: string | null
          postcode?: string | null
          country?: string | null
          latitude?: number | null
          longitude?: number | null
          logo_color_url?: string | null
          logo_white_url?: string | null
        }
        Update: {
          id?: string
          created_at?: string
          updated_at?: string
          company_name?: string
          co_short_name?: string | null
          company_types?: ('vendor' | 'customer' | 'water_authority')[] | null
          domain?: string | null
          email?: string | null
          phone?: string | null
          index?: number | null
          address_line1?: string | null
          address_line2?: string | null
          city?: string | null
          state?: string | null
          postcode?: string | null
          country?: string | null
          latitude?: number | null
          longitude?: number | null
          logo_color_url?: string | null
          logo_white_url?: string | null
        }
      }
      products: {
        Row: {
          id: string
          created_at: string
          updated_at: string
          vendor_id: string
          gw_id: string | null
          source: string | null
          unique_id: string | null
          listing: number | null
          name: string
          type_id: string | null
          category_id: string | null
          group_id: string | null
          dn_primary: number | null
          dn_secondary: number | null
          od_mm: number | null
          od_start: number | null
          od_end: number | null
          od_start2: number | null
          od_end2: number | null
          offtake_dn: number | null
          offtake_mm: number | null
          length_mm: number | null
          weight_kg: number | null
          turns_to_close: number | null
          range: string | null
          range1_min: number | null
          range1_max: number | null
          material: string | null
          pressure: string | null
          seat: string | null
          seal: string | null
          stem: string | null
          disc: string | null
          wedge: string | null
          closure: string | null
          bypass: string | null
          barrel: string | null
          coating: string | null
          liner: string | null
          end_type: string | null
          flange_type: string | null
          flanges: string | null
          offset_type: string | null
          top_mount: string | null
          angle: string | null
          condition: string | null
          location: string | null
          sale_type: string | null
          standard: string | null
          bolts_nuts: string | null
          gaskets: string | null
          sort: string | null
          brand: string | null
          manufacturer: string | null
          family: string | null
          description: string | null
          comments: string | null
          is_archived: boolean
          hide_vendor: boolean
          clearance: boolean
          sale_price_per_unit: number | null
          sale_qty: number | null
          moq: number | null
          qty_split: boolean
          bolts_qty: number | null
          country_of_origin: string | null
          vendor_code: string | null
        }
        Insert: {
          id?: string
          created_at?: string
          updated_at?: string
          vendor_id: string
          gw_id?: string | null
          source?: string | null
          unique_id?: string | null
          listing?: number | null
          name: string
          type_id?: string | null
          category_id?: string | null
          group_id?: string | null
          dn_primary?: number | null
          dn_secondary?: number | null
          od_mm?: number | null
          od_start?: number | null
          od_end?: number | null
          od_start2?: number | null
          od_end2?: number | null
          offtake_dn?: number | null
          offtake_mm?: number | null
          length_mm?: number | null
          weight_kg?: number | null
          turns_to_close?: number | null
          range?: string | null
          range1_min?: number | null
          range1_max?: number | null
          material?: string | null
          pressure?: string | null
          seat?: string | null
          seal?: string | null
          stem?: string | null
          disc?: string | null
          wedge?: string | null
          closure?: string | null
          bypass?: string | null
          barrel?: string | null
          coating?: string | null
          liner?: string | null
          end_type?: string | null
          flange_type?: string | null
          flanges?: string | null
          offset_type?: string | null
          top_mount?: string | null
          angle?: string | null
          condition?: string | null
          location?: string | null
          sale_type?: string | null
          standard?: string | null
          bolts_nuts?: string | null
          gaskets?: string | null
          sort?: string | null
          brand?: string | null
          manufacturer?: string | null
          family?: string | null
          description?: string | null
          comments?: string | null
          is_archived?: boolean
          hide_vendor?: boolean
          clearance?: boolean
          sale_price_per_unit?: number | null
          sale_qty?: number | null
          moq?: number | null
          qty_split?: boolean
          bolts_qty?: number | null
          country_of_origin?: string | null
          vendor_code?: string | null
        }
        Update: {
          id?: string
          created_at?: string
          updated_at?: string
          vendor_id?: string
          gw_id?: string | null
          source?: string | null
          unique_id?: string | null
          listing?: number | null
          name?: string
          type_id?: string | null
          category_id?: string | null
          group_id?: string | null
          dn_primary?: number | null
          dn_secondary?: number | null
          od_mm?: number | null
          od_start?: number | null
          od_end?: number | null
          od_start2?: number | null
          od_end2?: number | null
          offtake_dn?: number | null
          offtake_mm?: number | null
          length_mm?: number | null
          weight_kg?: number | null
          turns_to_close?: number | null
          range?: string | null
          range1_min?: number | null
          range1_max?: number | null
          material?: string | null
          pressure?: string | null
          seat?: string | null
          seal?: string | null
          stem?: string | null
          disc?: string | null
          wedge?: string | null
          closure?: string | null
          bypass?: string | null
          barrel?: string | null
          coating?: string | null
          liner?: string | null
          end_type?: string | null
          flange_type?: string | null
          flanges?: string | null
          offset_type?: string | null
          top_mount?: string | null
          angle?: string | null
          condition?: string | null
          location?: string | null
          sale_type?: string | null
          standard?: string | null
          bolts_nuts?: string | null
          gaskets?: string | null
          sort?: string | null
          brand?: string | null
          manufacturer?: string | null
          family?: string | null
          description?: string | null
          comments?: string | null
          is_archived?: boolean
          hide_vendor?: boolean
          clearance?: boolean
          sale_price_per_unit?: number | null
          sale_qty?: number | null
          moq?: number | null
          qty_split?: boolean
          bolts_qty?: number | null
          country_of_origin?: string | null
          vendor_code?: string | null
        }
      }
      gw_products: {
        Row: {
          id: string
          created_at: string
          updated_at: string
          name: string
          description: string | null
          brand: string | null
          family: string | null
          manufacturer: string | null
          sort: string | null
          comments: string | null
          type_id: string | null
          category_id: string | null
          group_id: string | null
          dn_primary: number | null
          dn_secondary: number | null
          od_mm: number | null
          od_start: number | null
          od_end: number | null
          od_start2: number | null
          od_end2: number | null
          offtake_dn: number | null
          offtake_mm: number | null
          length_mm: number | null
          weight_kg: number | null
          turns_to_close: number | null
          range: string | null
          range1_min: number | null
          range1_max: number | null
          end_type: string | null
          pressure: string | null
          flange_type: string | null
          flanges: string | null
          coating: string | null
          liner: string | null
          seat: string | null
          stem: string | null
          disc: string | null
          wedge: string | null
          seal: string | null
          closure: string | null
          bypass: string | null
          barrel: string | null
          offset_type: string | null
          top_mount: string | null
          angle: string | null
          condition: string | null
          location: string | null
          sale_type: string | null
          wa_code_id: string | null
          is_archived: boolean
        }
        Insert: {
          id?: string
          created_at?: string
          updated_at?: string
          name: string
          description?: string | null
          brand?: string | null
          family?: string | null
          manufacturer?: string | null
          sort?: string | null
          comments?: string | null
          type_id?: string | null
          category_id?: string | null
          group_id?: string | null
          dn_primary?: number | null
          dn_secondary?: number | null
          od_mm?: number | null
          od_start?: number | null
          od_end?: number | null
          od_start2?: number | null
          od_end2?: number | null
          offtake_dn?: number | null
          offtake_mm?: number | null
          length_mm?: number | null
          weight_kg?: number | null
          turns_to_close?: number | null
          range?: string | null
          range1_min?: number | null
          range1_max?: number | null
          end_type?: string | null
          pressure?: string | null
          flange_type?: string | null
          flanges?: string | null
          coating?: string | null
          liner?: string | null
          seat?: string | null
          stem?: string | null
          disc?: string | null
          wedge?: string | null
          seal?: string | null
          closure?: string | null
          bypass?: string | null
          barrel?: string | null
          offset_type?: string | null
          top_mount?: string | null
          angle?: string | null
          condition?: string | null
          location?: string | null
          sale_type?: string | null
          wa_code_id?: string | null
          is_archived?: boolean
        }
        Update: {
          id?: string
          created_at?: string
          updated_at?: string
          name?: string
          description?: string | null
          brand?: string | null
          family?: string | null
          manufacturer?: string | null
          sort?: string | null
          comments?: string | null
          type_id?: string | null
          category_id?: string | null
          group_id?: string | null
          dn_primary?: number | null
          dn_secondary?: number | null
          od_mm?: number | null
          od_start?: number | null
          od_end?: number | null
          od_start2?: number | null
          od_end2?: number | null
          offtake_dn?: number | null
          offtake_mm?: number | null
          length_mm?: number | null
          weight_kg?: number | null
          turns_to_close?: number | null
          range?: string | null
          range1_min?: number | null
          range1_max?: number | null
          end_type?: string | null
          pressure?: string | null
          flange_type?: string | null
          flanges?: string | null
          coating?: string | null
          liner?: string | null
          seat?: string | null
          stem?: string | null
          disc?: string | null
          wedge?: string | null
          seal?: string | null
          closure?: string | null
          bypass?: string | null
          barrel?: string | null
          offset_type?: string | null
          top_mount?: string | null
          angle?: string | null
          condition?: string | null
          location?: string | null
          sale_type?: string | null
          wa_code_id?: string | null
          is_archived?: boolean
        }
      }
      vendor_products: {
        Row: {
          id: string
          created_at: string
          updated_at: string
          gw_product_id: string
          vendor_id: string
          contact_user_id: string | null
          vendor_code: string | null
          listing: number | null
          sale_price_per_unit: number | null
          sale_qty: number | null
          sale_type: string | null
          moq: number | null
          qty_split: boolean
          hide_vendor: boolean
          clearance: boolean
          bolts_qty: number | null
          bolts_nuts: string | null
          country_of_origin: string | null
          comments: string | null
        }
        Insert: {
          id?: string
          created_at?: string
          updated_at?: string
          gw_product_id: string
          vendor_id: string
          contact_user_id?: string | null
          vendor_code?: string | null
          listing?: number | null
          sale_price_per_unit?: number | null
          sale_qty?: number | null
          sale_type?: string | null
          moq?: number | null
          qty_split?: boolean
          hide_vendor?: boolean
          clearance?: boolean
          bolts_qty?: number | null
          bolts_nuts?: string | null
          country_of_origin?: string | null
          comments?: string | null
        }
        Update: {
          id?: string
          created_at?: string
          updated_at?: string
          gw_product_id?: string
          vendor_id?: string
          contact_user_id?: string | null
          vendor_code?: string | null
          listing?: number | null
          sale_price_per_unit?: number | null
          sale_qty?: number | null
          sale_type?: string | null
          moq?: number | null
          qty_split?: boolean
          hide_vendor?: boolean
          clearance?: boolean
          bolts_qty?: number | null
          bolts_nuts?: string | null
          country_of_origin?: string | null
          comments?: string | null
        }
      }
      price_table: {
        Row: {
          id: string
          created_at: string
          updated_at: string
          vendor_id: string
          customer_id: string | null
          wa_code_id: string
          vendor_code: string | null
          customer_code: string | null
          price: number
        }
        Insert: {
          id?: string
          created_at?: string
          updated_at?: string
          vendor_id: string
          customer_id?: string | null
          wa_code_id: string
          vendor_code?: string | null
          customer_code?: string | null
          price: number
        }
        Update: {
          id?: string
          created_at?: string
          updated_at?: string
          vendor_id?: string
          customer_id?: string | null
          wa_code_id?: string
          vendor_code?: string | null
          customer_code?: string | null
          price?: number
        }
      }
      product_types: {
        Row: {
          id: string
          display: string
        }
        Insert: {
          id?: string
          display: string
        }
        Update: {
          id?: string
          display?: string
        }
      }
      product_categories: {
        Row: {
          id: string
          display: string
          type_id: string
        }
        Insert: {
          id?: string
          display: string
          type_id: string
        }
        Update: {
          id?: string
          display?: string
          type_id?: string
        }
      }
      product_groups: {
        Row: {
          id: string
          display: string
          category_id: string
        }
        Insert: {
          id?: string
          display: string
          category_id: string
        }
        Update: {
          id?: string
          display?: string
          category_id?: string
        }
      }
      spec_values: {
        Row: {
          id: string
          field: string
          value: string
          sort_order: number | null
        }
        Insert: {
          id?: string
          field: string
          value: string
          sort_order?: number | null
        }
        Update: {
          id?: string
          field?: string
          value?: string
          sort_order?: number | null
        }
      }
      spec_applicability: {
        Row: {
          id: string
          spec_value_id: string
          type_id: string | null
          category_id: string | null
          group_id: string | null
        }
        Insert: {
          id?: string
          spec_value_id: string
          type_id?: string | null
          category_id?: string | null
          group_id?: string | null
        }
        Update: {
          id?: string
          spec_value_id?: string
          type_id?: string | null
          category_id?: string | null
          group_id?: string | null
        }
      }
      wa_codes: {
        Row: {
          id: string
          created_at: string
          updated_at: string
          water_authority_id: string
          branch_id: string | null
          branch_contact_id: string | null
          wa_code: string
          wa_description: string | null
          type_id: string | null
          category_id: string | null
          group_id: string | null
          is_critical: boolean
          gw_product_id: string | null
          gw_listing: number | null
          product_id: string | null
        }
        Insert: {
          id?: string
          created_at?: string
          updated_at?: string
          water_authority_id: string
          branch_id?: string | null
          branch_contact_id?: string | null
          wa_code: string
          wa_description?: string | null
          type_id?: string | null
          category_id?: string | null
          group_id?: string | null
          is_critical?: boolean
          gw_product_id?: string | null
          gw_listing?: number | null
          product_id?: string | null
        }
        Update: {
          id?: string
          created_at?: string
          updated_at?: string
          water_authority_id?: string
          branch_id?: string | null
          branch_contact_id?: string | null
          wa_code?: string
          wa_description?: string | null
          type_id?: string | null
          category_id?: string | null
          group_id?: string | null
          is_critical?: boolean
          gw_product_id?: string | null
          gw_listing?: number | null
          product_id?: string | null
        }
      }
    }
    Views: {} // eslint-disable-line @typescript-eslint/no-empty-object-type
    Functions: {} // eslint-disable-line @typescript-eslint/no-empty-object-type
    Enums: {} // eslint-disable-line @typescript-eslint/no-empty-object-type
    CompositeTypes: {} // eslint-disable-line @typescript-eslint/no-empty-object-type
  }
}
