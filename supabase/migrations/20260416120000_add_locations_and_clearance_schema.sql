-- Create locations lookup table for clearance products
CREATE TABLE locations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name varchar(255) NOT NULL UNIQUE,
  sort_order integer,
  created_at timestamp with time zone DEFAULT now(),
  updated_at timestamp with time zone DEFAULT now()
);

-- Add location_id to vendor_products
ALTER TABLE vendor_products
ADD COLUMN location_id uuid REFERENCES locations(id) ON DELETE SET NULL;

-- Insert initial location values (Australian locations)
INSERT INTO locations (name, sort_order) VALUES
  ('Melbourne VIC', 1),
  ('Regional VIC', 2),
  ('Adelaide SA', 3),
  ('Regional SA', 4),
  ('Perth WA', 5),
  ('Regional WA', 6),
  ('Brisbane QLD', 7),
  ('Regional QLD', 8),
  ('Sydney NSW', 9),
  ('Regional NSW', 10),
  ('Canberra ACT', 11),
  ('Regional ACT', 12),
  ('Hobart TAS', 13),
  ('Regional TAS', 14),
  ('Darwin NT', 15),
  ('Regional NT', 16);

-- Enable RLS on locations table
ALTER TABLE locations ENABLE ROW LEVEL SECURITY;

-- RLS policy: anyone can read locations (they're a public lookup)
CREATE POLICY "locations_read_all" ON locations
  FOR SELECT USING (true);

-- RLS policy: only superuser/admin can insert locations
CREATE POLICY "locations_insert_superuser_admin" ON locations
  FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE profiles.id = auth.uid()
      AND (profiles.role = 'superuser'::user_role OR profiles.role = 'admin'::user_role)
    )
  );

-- RLS policy: only superuser/admin can update locations
CREATE POLICY "locations_update_superuser_admin" ON locations
  FOR UPDATE
  USING (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE profiles.id = auth.uid()
      AND (profiles.role = 'superuser'::user_role OR profiles.role = 'admin'::user_role)
    )
  );

-- RLS policy: only superuser/admin can delete locations
CREATE POLICY "locations_delete_superuser_admin" ON locations
  FOR DELETE
  USING (
    EXISTS (
      SELECT 1 FROM profiles
      WHERE profiles.id = auth.uid()
      AND (profiles.role = 'superuser'::user_role OR profiles.role = 'admin'::user_role)
    )
  );
