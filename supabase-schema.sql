-- Supabase SQL Schema for Inventory Management System
-- This script is idempotent: you can run it multiple times.

-- 1. Profiles (Users)
CREATE TABLE IF NOT EXISTS profiles (
  id UUID REFERENCES auth.users ON DELETE CASCADE PRIMARY KEY,
  email TEXT UNIQUE NOT NULL,
  fullname TEXT,
  role TEXT DEFAULT 'STAFF' CHECK (role IN ('ADMIN', 'MANAGER', 'STAFF')),
  createdat TIMESTAMPTZ DEFAULT NOW(),
  updatedat TIMESTAMPTZ DEFAULT NOW()
);

-- 2. Categories
CREATE TABLE IF NOT EXISTS categories (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  description TEXT,
  createdat TIMESTAMPTZ DEFAULT NOW()
);

-- 3. Suppliers
CREATE TABLE IF NOT EXISTS suppliers (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  name TEXT NOT NULL,
  contactperson TEXT,
  email TEXT,
  phone TEXT,
  address TEXT,
  createdat TIMESTAMPTZ DEFAULT NOW()
);

-- 4. Items (Inventory)
CREATE TABLE IF NOT EXISTS items (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  sku TEXT UNIQUE NOT NULL,
  name TEXT NOT NULL,
  description TEXT,
  categoryid UUID REFERENCES categories(id) ON DELETE SET NULL,
  supplierid UUID REFERENCES suppliers(id) ON DELETE SET NULL,
  quantity INTEGER DEFAULT 0,
  reorderlevel INTEGER DEFAULT 5,
  unit TEXT DEFAULT 'pcs',
  costprice DECIMAL(12,2) DEFAULT 0,
  sellingprice DECIMAL(12,2) DEFAULT 0,
  location TEXT,
  status TEXT GENERATED ALWAYS AS (
    CASE 
      WHEN quantity = 0 THEN 'OUT_OF_STOCK'
      WHEN quantity <= reorderlevel THEN 'LOW_STOCK'
      ELSE 'IN_STOCK'
    END
  ) STORED,
  createdat TIMESTAMPTZ DEFAULT NOW(),
  updatedat TIMESTAMPTZ DEFAULT NOW()
);

-- 5. Movements (Stock Transactions)
CREATE TABLE IF NOT EXISTS movements (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  itemid UUID REFERENCES items(id) ON DELETE CASCADE NOT NULL,
  type TEXT CHECK (type IN ('INBOUND', 'OUTBOUND', 'ADJUSTMENT')) NOT NULL,
  quantity INTEGER NOT NULL,
  prevstock INTEGER NOT NULL,
  newstock INTEGER NOT NULL,
  userid UUID REFERENCES profiles(id) ON DELETE SET NULL,
  notes TEXT,
  timestamp TIMESTAMPTZ DEFAULT NOW()
);

-- 6. Inventory Counts (Audits)
CREATE TABLE IF NOT EXISTS inventory_counts (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  warehouse TEXT NOT NULL,
  status TEXT CHECK (status IN ('IN_PROGRESS', 'COMPLETED', 'CANCELLED')) DEFAULT 'IN_PROGRESS',
  totalitems INTEGER DEFAULT 0,
  createdat TIMESTAMPTZ DEFAULT NOW(),
  updatedat TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS inventory_count_items (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  countid UUID REFERENCES inventory_counts(id) ON DELETE CASCADE,
  itemid UUID REFERENCES items(id) ON DELETE CASCADE,
  name TEXT,
  sku TEXT,
  expectedqty INTEGER NOT NULL,
  countedqty INTEGER DEFAULT 0,
  variance INTEGER DEFAULT 0,
  createdat TIMESTAMPTZ DEFAULT NOW()
);

-- 7. App Settings
CREATE TABLE IF NOT EXISTS app_settings (
  id TEXT PRIMARY KEY,
  company_name TEXT DEFAULT 'ACASA DESIGN',
  company_email TEXT,
  company_phone TEXT,
  currency TEXT DEFAULT 'USD',
  timezone TEXT DEFAULT 'UTC',
  updatedat TIMESTAMPTZ DEFAULT NOW()
);

-- 8. Row Level Security (RLS)
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE suppliers ENABLE ROW LEVEL SECURITY;
ALTER TABLE items ENABLE ROW LEVEL SECURITY;
ALTER TABLE movements ENABLE ROW LEVEL SECURITY;
ALTER TABLE inventory_counts ENABLE ROW LEVEL SECURITY;
ALTER TABLE inventory_count_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_settings ENABLE ROW LEVEL SECURITY;

-- 9. Policies cleanup and creation
-- Rules: Everyone authenticated can read and write (simplified for development)
DO $$ 
BEGIN
    DROP POLICY IF EXISTS "Allow authenticated manage profiles" ON profiles;
    DROP POLICY IF EXISTS "Allow authenticated manage categories" ON categories;
    DROP POLICY IF EXISTS "Allow authenticated manage suppliers" ON suppliers;
    DROP POLICY IF EXISTS "Allow authenticated manage items" ON items;
    DROP POLICY IF EXISTS "Allow authenticated manage movements" ON movements;
    DROP POLICY IF EXISTS "Allow authenticated manage counts" ON inventory_counts;
    DROP POLICY IF EXISTS "Allow authenticated manage count items" ON inventory_count_items;
    DROP POLICY IF EXISTS "Allow authenticated manage app_settings" ON app_settings;
END $$;

CREATE POLICY "Allow authenticated manage profiles" ON profiles FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Allow authenticated manage categories" ON categories FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Allow authenticated manage suppliers" ON suppliers FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Allow authenticated manage items" ON items FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Allow authenticated manage movements" ON movements FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Allow authenticated manage counts" ON inventory_counts FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Allow authenticated manage count items" ON inventory_count_items FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "Allow authenticated manage app_settings" ON app_settings FOR ALL TO authenticated USING (true) WITH CHECK (true);

-- Insert default settings if not exists
INSERT INTO app_settings (id, company_name) VALUES ('default', 'ACASA DESIGN') ON CONFLICT (id) DO NOTHING;

-- 9. Triggers for Profiles
-- This ensures every user has a profile automatically
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.profiles (id, email, fullname, role)
  VALUES (new.id, new.email, new.raw_user_meta_data->>'full_name', 'STAFF');
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();



