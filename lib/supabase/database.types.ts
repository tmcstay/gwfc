export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  // Allows to automatically instantiate createClient with right options
  // instead of createClient<Database, { PostgrestVersion: 'XX' }>(URL, KEY)
  __InternalSupabase: {
    PostgrestVersion: "14.4"
  }
  public: {
    Tables: {
      companies: {
        Row: {
          address_line1: string | null
          address_line2: string | null
          city: string | null
          co_short_name: string | null
          company_name: string
          company_types: Database["public"]["Enums"]["company_type"][] | null
          country: string | null
          created_at: string | null
          domain: string | null
          email: string | null
          id: string
          latitude: number | null
          logo_color_url: string | null
          logo_white_url: string | null
          longitude: number | null
          phone: string | null
          postcode: string | null
          sort_index: number | null
          state: string | null
          updated_at: string | null
        }
        Insert: {
          address_line1?: string | null
          address_line2?: string | null
          city?: string | null
          co_short_name?: string | null
          company_name: string
          company_types?: Database["public"]["Enums"]["company_type"][] | null
          country?: string | null
          created_at?: string | null
          domain?: string | null
          email?: string | null
          id?: string
          latitude?: number | null
          logo_color_url?: string | null
          logo_white_url?: string | null
          longitude?: number | null
          phone?: string | null
          postcode?: string | null
          sort_index?: number | null
          state?: string | null
          updated_at?: string | null
        }
        Update: {
          address_line1?: string | null
          address_line2?: string | null
          city?: string | null
          co_short_name?: string | null
          company_name?: string
          company_types?: Database["public"]["Enums"]["company_type"][] | null
          country?: string | null
          created_at?: string | null
          domain?: string | null
          email?: string | null
          id?: string
          latitude?: number | null
          logo_color_url?: string | null
          logo_white_url?: string | null
          longitude?: number | null
          phone?: string | null
          postcode?: string | null
          sort_index?: number | null
          state?: string | null
          updated_at?: string | null
        }
        Relationships: []
      }
      company_branches: {
        Row: {
          address_line1: string | null
          address_line2: string | null
          branch_name: string
          city: string | null
          company_id: string
          company_level: Database["public"]["Enums"]["company_level"]
          country: string | null
          created_at: string | null
          email: string | null
          id: string
          latitude: number | null
          longitude: number | null
          phone: string | null
          postcode: string | null
          state: string | null
          updated_at: string | null
        }
        Insert: {
          address_line1?: string | null
          address_line2?: string | null
          branch_name: string
          city?: string | null
          company_id: string
          company_level?: Database["public"]["Enums"]["company_level"]
          country?: string | null
          created_at?: string | null
          email?: string | null
          id?: string
          latitude?: number | null
          longitude?: number | null
          phone?: string | null
          postcode?: string | null
          state?: string | null
          updated_at?: string | null
        }
        Update: {
          address_line1?: string | null
          address_line2?: string | null
          branch_name?: string
          city?: string | null
          company_id?: string
          company_level?: Database["public"]["Enums"]["company_level"]
          country?: string | null
          created_at?: string | null
          email?: string | null
          id?: string
          latitude?: number | null
          longitude?: number | null
          phone?: string | null
          postcode?: string | null
          state?: string | null
          updated_at?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "company_branches_company_id_fkey"
            columns: ["company_id"]
            isOneToOne: false
            referencedRelation: "companies"
            referencedColumns: ["id"]
          },
        ]
      }
      gw_products: {
        Row: {
          angle: string | null
          barrel: string | null
          brand: string | null
          bypass: string | null
          category_id: string | null
          closure: string | null
          coating: string | null
          comments: string | null
          condition: string | null
          created_at: string | null
          description: string | null
          disc: string | null
          dn_primary: number | null
          dn_secondary: number | null
          end_type: string | null
          family: string | null
          flange_type: string | null
          flanges: string | null
          group_id: string | null
          id: string
          is_archived: boolean | null
          length_mm: number | null
          liner: string | null
          location: string | null
          manufacturer: string | null
          name: string
          od_end: number | null
          od_end2: number | null
          od_mm: number | null
          od_start: number | null
          od_start2: number | null
          offset_type: string | null
          offtake_dn: number | null
          offtake_mm: number | null
          pressure: string | null
          range: string | null
          range1_max: number | null
          range1_min: number | null
          sale_type: string | null
          seal: string | null
          seat: string | null
          sort: string | null
          stem: string | null
          top_mount: string | null
          turns_to_close: number | null
          type_id: string | null
          updated_at: string | null
          wa_code_id: string | null
          wedge: string | null
          weight_kg: number | null
        }
        Insert: {
          angle?: string | null
          barrel?: string | null
          brand?: string | null
          bypass?: string | null
          category_id?: string | null
          closure?: string | null
          coating?: string | null
          comments?: string | null
          condition?: string | null
          created_at?: string | null
          description?: string | null
          disc?: string | null
          dn_primary?: number | null
          dn_secondary?: number | null
          end_type?: string | null
          family?: string | null
          flange_type?: string | null
          flanges?: string | null
          group_id?: string | null
          id?: string
          is_archived?: boolean | null
          length_mm?: number | null
          liner?: string | null
          location?: string | null
          manufacturer?: string | null
          name: string
          od_end?: number | null
          od_end2?: number | null
          od_mm?: number | null
          od_start?: number | null
          od_start2?: number | null
          offset_type?: string | null
          offtake_dn?: number | null
          offtake_mm?: number | null
          pressure?: string | null
          range?: string | null
          range1_max?: number | null
          range1_min?: number | null
          sale_type?: string | null
          seal?: string | null
          seat?: string | null
          sort?: string | null
          stem?: string | null
          top_mount?: string | null
          turns_to_close?: number | null
          type_id?: string | null
          updated_at?: string | null
          wa_code_id?: string | null
          wedge?: string | null
          weight_kg?: number | null
        }
        Update: {
          angle?: string | null
          barrel?: string | null
          brand?: string | null
          bypass?: string | null
          category_id?: string | null
          closure?: string | null
          coating?: string | null
          comments?: string | null
          condition?: string | null
          created_at?: string | null
          description?: string | null
          disc?: string | null
          dn_primary?: number | null
          dn_secondary?: number | null
          end_type?: string | null
          family?: string | null
          flange_type?: string | null
          flanges?: string | null
          group_id?: string | null
          id?: string
          is_archived?: boolean | null
          length_mm?: number | null
          liner?: string | null
          location?: string | null
          manufacturer?: string | null
          name?: string
          od_end?: number | null
          od_end2?: number | null
          od_mm?: number | null
          od_start?: number | null
          od_start2?: number | null
          offset_type?: string | null
          offtake_dn?: number | null
          offtake_mm?: number | null
          pressure?: string | null
          range?: string | null
          range1_max?: number | null
          range1_min?: number | null
          sale_type?: string | null
          seal?: string | null
          seat?: string | null
          sort?: string | null
          stem?: string | null
          top_mount?: string | null
          turns_to_close?: number | null
          type_id?: string | null
          updated_at?: string | null
          wa_code_id?: string | null
          wedge?: string | null
          weight_kg?: number | null
        }
        Relationships: [
          {
            foreignKeyName: "gw_products_category_id_fkey"
            columns: ["category_id"]
            isOneToOne: false
            referencedRelation: "product_categories"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gw_products_group_id_fkey"
            columns: ["group_id"]
            isOneToOne: false
            referencedRelation: "product_groups"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gw_products_type_id_fkey"
            columns: ["type_id"]
            isOneToOne: false
            referencedRelation: "product_types"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gw_products_wa_code_id_fkey"
            columns: ["wa_code_id"]
            isOneToOne: false
            referencedRelation: "wa_codes"
            referencedColumns: ["id"]
          },
        ]
      }
      locations: {
        Row: {
          created_at: string | null
          id: string
          name: string
          sort_order: number | null
          updated_at: string | null
        }
        Insert: {
          created_at?: string | null
          id?: string
          name: string
          sort_order?: number | null
          updated_at?: string | null
        }
        Update: {
          created_at?: string | null
          id?: string
          name?: string
          sort_order?: number | null
          updated_at?: string | null
        }
        Relationships: []
      }
      price_table: {
        Row: {
          created_at: string | null
          customer_code: string | null
          customer_id: string | null
          id: string
          price: number
          updated_at: string | null
          vendor_code: string | null
          vendor_id: string
          wa_code_id: string
        }
        Insert: {
          created_at?: string | null
          customer_code?: string | null
          customer_id?: string | null
          id?: string
          price: number
          updated_at?: string | null
          vendor_code?: string | null
          vendor_id: string
          wa_code_id: string
        }
        Update: {
          created_at?: string | null
          customer_code?: string | null
          customer_id?: string | null
          id?: string
          price?: number
          updated_at?: string | null
          vendor_code?: string | null
          vendor_id?: string
          wa_code_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "price_table_customer_id_fkey"
            columns: ["customer_id"]
            isOneToOne: false
            referencedRelation: "companies"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "price_table_vendor_id_fkey"
            columns: ["vendor_id"]
            isOneToOne: false
            referencedRelation: "companies"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "price_table_wa_code_id_fkey"
            columns: ["wa_code_id"]
            isOneToOne: false
            referencedRelation: "wa_codes"
            referencedColumns: ["id"]
          },
        ]
      }
      product_applications: {
        Row: {
          application: Database["public"]["Enums"]["application_type"]
          gw_product_id: string
        }
        Insert: {
          application: Database["public"]["Enums"]["application_type"]
          gw_product_id: string
        }
        Update: {
          application?: Database["public"]["Enums"]["application_type"]
          gw_product_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "product_applications_gw_product_id_fkey"
            columns: ["gw_product_id"]
            isOneToOne: false
            referencedRelation: "gw_products"
            referencedColumns: ["id"]
          },
        ]
      }
      product_approvals: {
        Row: {
          approval_name: string
          gw_product_id: string
          id: string
        }
        Insert: {
          approval_name: string
          gw_product_id: string
          id?: string
        }
        Update: {
          approval_name?: string
          gw_product_id?: string
          id?: string
        }
        Relationships: [
          {
            foreignKeyName: "product_approvals_gw_product_id_fkey"
            columns: ["gw_product_id"]
            isOneToOne: false
            referencedRelation: "gw_products"
            referencedColumns: ["id"]
          },
        ]
      }
      product_categories: {
        Row: {
          display: string
          id: string
          type_id: string
        }
        Insert: {
          display: string
          id?: string
          type_id: string
        }
        Update: {
          display?: string
          id?: string
          type_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "product_categories_type_id_fkey"
            columns: ["type_id"]
            isOneToOne: false
            referencedRelation: "product_types"
            referencedColumns: ["id"]
          },
        ]
      }
      product_files: {
        Row: {
          created_at: string | null
          file_name: string | null
          file_type: string | null
          gw_product_id: string
          id: string
          storage_url: string
        }
        Insert: {
          created_at?: string | null
          file_name?: string | null
          file_type?: string | null
          gw_product_id: string
          id?: string
          storage_url: string
        }
        Update: {
          created_at?: string | null
          file_name?: string | null
          file_type?: string | null
          gw_product_id?: string
          id?: string
          storage_url?: string
        }
        Relationships: [
          {
            foreignKeyName: "product_files_gw_product_id_fkey"
            columns: ["gw_product_id"]
            isOneToOne: false
            referencedRelation: "gw_products"
            referencedColumns: ["id"]
          },
        ]
      }
      product_groups: {
        Row: {
          category_id: string
          display: string
          id: string
        }
        Insert: {
          category_id: string
          display: string
          id?: string
        }
        Update: {
          category_id?: string
          display?: string
          id?: string
        }
        Relationships: [
          {
            foreignKeyName: "product_groups_category_id_fkey"
            columns: ["category_id"]
            isOneToOne: false
            referencedRelation: "product_categories"
            referencedColumns: ["id"]
          },
        ]
      }
      product_images: {
        Row: {
          created_at: string | null
          gw_product_id: string
          id: string
          sort_order: number | null
          storage_url: string
        }
        Insert: {
          created_at?: string | null
          gw_product_id: string
          id?: string
          sort_order?: number | null
          storage_url: string
        }
        Update: {
          created_at?: string | null
          gw_product_id?: string
          id?: string
          sort_order?: number | null
          storage_url?: string
        }
        Relationships: [
          {
            foreignKeyName: "product_images_gw_product_id_fkey"
            columns: ["gw_product_id"]
            isOneToOne: false
            referencedRelation: "gw_products"
            referencedColumns: ["id"]
          },
        ]
      }
      product_standards: {
        Row: {
          gw_product_id: string
          id: string
          standard: string
        }
        Insert: {
          gw_product_id: string
          id?: string
          standard: string
        }
        Update: {
          gw_product_id?: string
          id?: string
          standard?: string
        }
        Relationships: [
          {
            foreignKeyName: "product_standards_gw_product_id_fkey"
            columns: ["gw_product_id"]
            isOneToOne: false
            referencedRelation: "gw_products"
            referencedColumns: ["id"]
          },
        ]
      }
      product_types: {
        Row: {
          display: string
          id: string
        }
        Insert: {
          display: string
          id?: string
        }
        Update: {
          display?: string
          id?: string
        }
        Relationships: []
      }
      profiles: {
        Row: {
          company_id: string | null
          created_at: string | null
          first_name: string | null
          id: string
          is_active: boolean | null
          last_name: string | null
          phone: string | null
          role: Database["public"]["Enums"]["user_role"]
          updated_at: string | null
        }
        Insert: {
          company_id?: string | null
          created_at?: string | null
          first_name?: string | null
          id: string
          is_active?: boolean | null
          last_name?: string | null
          phone?: string | null
          role?: Database["public"]["Enums"]["user_role"]
          updated_at?: string | null
        }
        Update: {
          company_id?: string | null
          created_at?: string | null
          first_name?: string | null
          id?: string
          is_active?: boolean | null
          last_name?: string | null
          phone?: string | null
          role?: Database["public"]["Enums"]["user_role"]
          updated_at?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "profiles_company_fk"
            columns: ["company_id"]
            isOneToOne: false
            referencedRelation: "companies"
            referencedColumns: ["id"]
          },
        ]
      }
      spec_applicability: {
        Row: {
          category_id: string | null
          group_id: string | null
          id: string
          spec_value_id: string
          type_id: string | null
        }
        Insert: {
          category_id?: string | null
          group_id?: string | null
          id?: string
          spec_value_id: string
          type_id?: string | null
        }
        Update: {
          category_id?: string | null
          group_id?: string | null
          id?: string
          spec_value_id?: string
          type_id?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "spec_applicability_category_id_fkey"
            columns: ["category_id"]
            isOneToOne: false
            referencedRelation: "product_categories"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "spec_applicability_group_id_fkey"
            columns: ["group_id"]
            isOneToOne: false
            referencedRelation: "product_groups"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "spec_applicability_spec_value_id_fkey"
            columns: ["spec_value_id"]
            isOneToOne: false
            referencedRelation: "spec_values"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "spec_applicability_type_id_fkey"
            columns: ["type_id"]
            isOneToOne: false
            referencedRelation: "product_types"
            referencedColumns: ["id"]
          },
        ]
      }
      spec_values: {
        Row: {
          field: Database["public"]["Enums"]["spec_field"]
          id: string
          sort_order: number | null
          value: string
        }
        Insert: {
          field: Database["public"]["Enums"]["spec_field"]
          id?: string
          sort_order?: number | null
          value: string
        }
        Update: {
          field?: Database["public"]["Enums"]["spec_field"]
          id?: string
          sort_order?: number | null
          value?: string
        }
        Relationships: []
      }
      vendor_distributors: {
        Row: {
          distributor_id: string
          id: string
          is_approved: boolean | null
          is_sub_distributor: boolean | null
          vendor_product_id: string
        }
        Insert: {
          distributor_id: string
          id?: string
          is_approved?: boolean | null
          is_sub_distributor?: boolean | null
          vendor_product_id: string
        }
        Update: {
          distributor_id?: string
          id?: string
          is_approved?: boolean | null
          is_sub_distributor?: boolean | null
          vendor_product_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "vendor_distributors_distributor_id_fkey"
            columns: ["distributor_id"]
            isOneToOne: false
            referencedRelation: "companies"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "vendor_distributors_vendor_product_id_fkey"
            columns: ["vendor_product_id"]
            isOneToOne: false
            referencedRelation: "vendor_products"
            referencedColumns: ["id"]
          },
        ]
      }
      vendor_product_materials: {
        Row: {
          material: string
          vendor_product_id: string
        }
        Insert: {
          material: string
          vendor_product_id: string
        }
        Update: {
          material?: string
          vendor_product_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "vendor_product_materials_vendor_product_id_fkey"
            columns: ["vendor_product_id"]
            isOneToOne: false
            referencedRelation: "vendor_products"
            referencedColumns: ["id"]
          },
        ]
      }
      vendor_products: {
        Row: {
          bolts_nuts: string | null
          bolts_qty: number | null
          clearance: boolean | null
          comments: string | null
          contact_user_id: string | null
          country_of_origin: string | null
          created_at: string | null
          gw_product_id: string
          hide_vendor: boolean | null
          id: string
          listing: number | null
          location_id: string | null
          moq: number | null
          qty_split: boolean | null
          sale_price_per_unit: number | null
          sale_qty: number | null
          sale_type: string | null
          updated_at: string | null
          vendor_code: string | null
          vendor_id: string
        }
        Insert: {
          bolts_nuts?: string | null
          bolts_qty?: number | null
          clearance?: boolean | null
          comments?: string | null
          contact_user_id?: string | null
          country_of_origin?: string | null
          created_at?: string | null
          gw_product_id: string
          hide_vendor?: boolean | null
          id?: string
          listing?: number | null
          location_id?: string | null
          moq?: number | null
          qty_split?: boolean | null
          sale_price_per_unit?: number | null
          sale_qty?: number | null
          sale_type?: string | null
          updated_at?: string | null
          vendor_code?: string | null
          vendor_id: string
        }
        Update: {
          bolts_nuts?: string | null
          bolts_qty?: number | null
          clearance?: boolean | null
          comments?: string | null
          contact_user_id?: string | null
          country_of_origin?: string | null
          created_at?: string | null
          gw_product_id?: string
          hide_vendor?: boolean | null
          id?: string
          listing?: number | null
          location_id?: string | null
          moq?: number | null
          qty_split?: boolean | null
          sale_price_per_unit?: number | null
          sale_qty?: number | null
          sale_type?: string | null
          updated_at?: string | null
          vendor_code?: string | null
          vendor_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "vendor_products_gw_product_id_fkey"
            columns: ["gw_product_id"]
            isOneToOne: false
            referencedRelation: "gw_products"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "vendor_products_location_id_fkey"
            columns: ["location_id"]
            isOneToOne: false
            referencedRelation: "locations"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "vendor_products_vendor_id_fkey"
            columns: ["vendor_id"]
            isOneToOne: false
            referencedRelation: "companies"
            referencedColumns: ["id"]
          },
        ]
      }
      wa_code_alternatives: {
        Row: {
          alt_code: string
          created_at: string | null
          id: string
          notes: string | null
          wa_code_id: string
        }
        Insert: {
          alt_code: string
          created_at?: string | null
          id?: string
          notes?: string | null
          wa_code_id: string
        }
        Update: {
          alt_code?: string
          created_at?: string | null
          id?: string
          notes?: string | null
          wa_code_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "wa_code_alternatives_wa_code_id_fkey"
            columns: ["wa_code_id"]
            isOneToOne: false
            referencedRelation: "wa_codes"
            referencedColumns: ["id"]
          },
        ]
      }
      wa_codes: {
        Row: {
          branch_contact_id: string | null
          branch_id: string | null
          category_id: string | null
          created_at: string | null
          group_id: string | null
          gw_listing: number | null
          gw_product_id: string | null
          id: string
          is_critical: boolean | null
          type_id: string | null
          updated_at: string | null
          wa_code: string
          wa_description: string | null
          water_authority_id: string
        }
        Insert: {
          branch_contact_id?: string | null
          branch_id?: string | null
          category_id?: string | null
          created_at?: string | null
          group_id?: string | null
          gw_listing?: number | null
          gw_product_id?: string | null
          id?: string
          is_critical?: boolean | null
          type_id?: string | null
          updated_at?: string | null
          wa_code: string
          wa_description?: string | null
          water_authority_id: string
        }
        Update: {
          branch_contact_id?: string | null
          branch_id?: string | null
          category_id?: string | null
          created_at?: string | null
          group_id?: string | null
          gw_listing?: number | null
          gw_product_id?: string | null
          id?: string
          is_critical?: boolean | null
          type_id?: string | null
          updated_at?: string | null
          wa_code?: string
          wa_description?: string | null
          water_authority_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "wa_codes_branch_id_fkey"
            columns: ["branch_id"]
            isOneToOne: false
            referencedRelation: "company_branches"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "wa_codes_category_id_fkey"
            columns: ["category_id"]
            isOneToOne: false
            referencedRelation: "product_categories"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "wa_codes_group_id_fkey"
            columns: ["group_id"]
            isOneToOne: false
            referencedRelation: "product_groups"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "wa_codes_gw_product_fk"
            columns: ["gw_product_id"]
            isOneToOne: false
            referencedRelation: "gw_products"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "wa_codes_type_id_fkey"
            columns: ["type_id"]
            isOneToOne: false
            referencedRelation: "product_types"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "wa_codes_water_authority_id_fkey"
            columns: ["water_authority_id"]
            isOneToOne: false
            referencedRelation: "companies"
            referencedColumns: ["id"]
          },
        ]
      }
      wa_stock_availability: {
        Row: {
          branch_id: string | null
          created_at: string | null
          id: string
          is_available: boolean | null
          quantity: number | null
          reported_by_wa_id: string
          updated_at: string | null
          wa_code_id: string
        }
        Insert: {
          branch_id?: string | null
          created_at?: string | null
          id?: string
          is_available?: boolean | null
          quantity?: number | null
          reported_by_wa_id: string
          updated_at?: string | null
          wa_code_id: string
        }
        Update: {
          branch_id?: string | null
          created_at?: string | null
          id?: string
          is_available?: boolean | null
          quantity?: number | null
          reported_by_wa_id?: string
          updated_at?: string | null
          wa_code_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "wa_stock_availability_branch_id_fkey"
            columns: ["branch_id"]
            isOneToOne: false
            referencedRelation: "company_branches"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "wa_stock_availability_reported_by_wa_id_fkey"
            columns: ["reported_by_wa_id"]
            isOneToOne: false
            referencedRelation: "companies"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "wa_stock_availability_wa_code_id_fkey"
            columns: ["wa_code_id"]
            isOneToOne: false
            referencedRelation: "wa_codes"
            referencedColumns: ["id"]
          },
        ]
      }
      wa_stock_visibility: {
        Row: {
          id: string
          sharing_wa_id: string
          visible_to_wa_id: string
        }
        Insert: {
          id?: string
          sharing_wa_id: string
          visible_to_wa_id: string
        }
        Update: {
          id?: string
          sharing_wa_id?: string
          visible_to_wa_id?: string
        }
        Relationships: [
          {
            foreignKeyName: "wa_stock_visibility_sharing_wa_id_fkey"
            columns: ["sharing_wa_id"]
            isOneToOne: false
            referencedRelation: "companies"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "wa_stock_visibility_visible_to_wa_id_fkey"
            columns: ["visible_to_wa_id"]
            isOneToOne: false
            referencedRelation: "companies"
            referencedColumns: ["id"]
          },
        ]
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      [_ in never]: never
    }
    Enums: {
      application_type:
        | "water"
        | "wastewater"
        | "sewer"
        | "irrigation"
        | "gas"
        | "fire"
        | "oil"
        | "chemical"
      company_level: "head_office" | "branch"
      company_type: "vendor" | "customer" | "water_authority"
      spec_field:
        | "angle"
        | "barrel"
        | "bolts_nuts"
        | "bypass"
        | "closure"
        | "coating"
        | "condition"
        | "disc"
        | "end_type"
        | "flange_type"
        | "flanges"
        | "gaskets"
        | "liner"
        | "location"
        | "material"
        | "offset"
        | "pressure"
        | "sale_type"
        | "seal"
        | "seat"
        | "standard"
        | "stem"
        | "top_mount"
        | "wedge"
      user_role: "superuser" | "admin" | "editor" | "wa_user" | "user"
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type DatabaseWithoutInternals = Omit<Database, "__InternalSupabase">

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] &
        DefaultSchema["Views"])
    ? (DefaultSchema["Tables"] &
        DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
        Row: infer R
      }
      ? R
      : never
    : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Insert: infer I
      }
      ? I
      : never
    : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never,
> = DefaultSchemaTableNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
    ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
        Update: infer U
      }
      ? U
      : never
    : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never = never,
> = DefaultSchemaEnumNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
    ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
    : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never = never,
> = PublicCompositeTypeNameOrOptions extends {
  schema: keyof DatabaseWithoutInternals
}
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
    ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
    : never

export const Constants = {
  public: {
    Enums: {
      application_type: [
        "water",
        "wastewater",
        "sewer",
        "irrigation",
        "gas",
        "fire",
        "oil",
        "chemical",
      ],
      company_level: ["head_office", "branch"],
      company_type: ["vendor", "customer", "water_authority"],
      spec_field: [
        "angle",
        "barrel",
        "bolts_nuts",
        "bypass",
        "closure",
        "coating",
        "condition",
        "disc",
        "end_type",
        "flange_type",
        "flanges",
        "gaskets",
        "liner",
        "location",
        "material",
        "offset",
        "pressure",
        "sale_type",
        "seal",
        "seat",
        "standard",
        "stem",
        "top_mount",
        "wedge",
      ],
      user_role: ["superuser", "admin", "editor", "wa_user", "user"],
    },
  },
} as const
