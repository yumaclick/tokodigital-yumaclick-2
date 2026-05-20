-- =========================================================
-- FULL SQL SCHEMA FOR DIGITAL STORE PRO (FINAL VERSION)
-- =========================================================
-- How to use:
-- 1. Go to your Supabase Dashboard
-- 2. Open "SQL Editor"
-- 3. Create a "New Query"
-- 4. Paste ALL of the code below
-- 5. Click "Run"
-- =========================================================

-- 1. ENABLE EXTENSIONS
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 2. TABLES DEFINITIONS

-- Profiles: Main user table extending auth.users
CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID REFERENCES auth.users NOT NULL PRIMARY KEY,
  email TEXT,
  role TEXT DEFAULT 'user', -- 'user', 'admin'
  full_name TEXT,
  affiliate_code TEXT UNIQUE,
  referred_by TEXT, -- Affiliate code of the person who referred this user
  phone TEXT,
  balance NUMERIC DEFAULT 0, -- Current affiliate commission balance
  bank_name TEXT,
  bank_number TEXT,
  bank_holder TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Categories: Product grouping
CREATE TABLE IF NOT EXISTS public.categories (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  name TEXT NOT NULL,
  slug TEXT NOT NULL UNIQUE,
  is_active BOOLEAN DEFAULT true,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Products: Digital items/source codes catalog
CREATE TABLE IF NOT EXISTS public.products (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  name TEXT NOT NULL,
  description TEXT,
  price NUMERIC NOT NULL,
  discount_price NUMERIC,
  cost_price NUMERIC DEFAULT 0, -- Base cost for profit calculation
  category TEXT, -- Legacy text category
  category_id UUID REFERENCES public.categories(id), -- Linked category
  image_url TEXT,
  file_url TEXT, -- Source code or digital file download link
  framework TEXT,
  database_tech TEXT,
  cms_deployment TEXT,
  demo_url TEXT,
  support_duration TEXT,
  is_active BOOLEAN DEFAULT true,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Vouchers: Promo codes
CREATE TABLE IF NOT EXISTS public.vouchers (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  code TEXT NOT NULL UNIQUE,
  discount_type TEXT NOT NULL, -- 'fixed' or 'percent'
  discount_value NUMERIC NOT NULL,
  product_id UUID REFERENCES public.products(id), -- Optional: restrict to specific product
  is_active BOOLEAN DEFAULT true,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Orders: Transaction records
CREATE TABLE IF NOT EXISTS public.orders (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  user_id UUID REFERENCES public.profiles(id), -- For registered users
  total_amount NUMERIC NOT NULL,
  subtotal NUMERIC,
  discount_amount NUMERIC DEFAULT 0,
  voucher_code TEXT,
  status TEXT DEFAULT 'pending', -- 'pending', 'processing', 'completed', 'cancelled'
  commission_paid BOOLEAN DEFAULT false, -- Tracks if affiliate commission has been processed
  payment_method TEXT, -- 'TRANSFER', 'EWALLET', 'QRIS', 'PAKASIR'
  payment_proof TEXT, -- URL to uploaded image for manual payments
  items JSONB, -- Array of product snapshorts in the order
  guest_info JSONB, -- { email, name, phone } for guest checkouts
  created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Commission History: Detailed earnings log for affiliates
CREATE TABLE IF NOT EXISTS public.commission_history (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  affiliate_id UUID REFERENCES public.profiles(id),
  order_id UUID REFERENCES public.orders(id),
  amount NUMERIC NOT NULL,
  source_buyer TEXT, -- Name or email of the buyer
  products TEXT, -- Summary of products purchased
  created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Withdrawals: Requests to payout affiliate balance
CREATE TABLE IF NOT EXISTS public.withdrawals (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  user_id UUID REFERENCES public.profiles(id),
  amount NUMERIC NOT NULL,
  status TEXT DEFAULT 'pending', -- 'pending', 'approved', 'rejected', 'completed'
  bank_info TEXT, -- Formatted string of bank details at time of request
  admin_note TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL,
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- Settings: Global app configuration (JSON Store)
CREATE TABLE IF NOT EXISTS public.settings (
  key TEXT PRIMARY KEY, -- 'store_settings'
  value JSONB
);

-- 3. ROW LEVEL SECURITY (RLS) SETUP

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vouchers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.commission_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.withdrawals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.settings ENABLE ROW LEVEL SECURITY;

-- 4. POLICIES DEFINITION

-- PROFILES
DROP POLICY IF EXISTS "Profiles viewable by users" ON public.profiles;
CREATE POLICY "Profiles viewable by users" ON public.profiles FOR SELECT USING (true);
DROP POLICY IF EXISTS "Profiles updateable by owners" ON public.profiles;
CREATE POLICY "Profiles updateable by owners" ON public.profiles FOR UPDATE USING (auth.uid() = id);
DROP POLICY IF EXISTS "Profiles insertable by auth" ON public.profiles;
CREATE POLICY "Profiles insertable by auth" ON public.profiles FOR INSERT WITH CHECK (auth.uid() = id);

-- CATEGORIES
DROP POLICY IF EXISTS "Categories viewable by all" ON public.categories;
CREATE POLICY "Categories viewable by all" ON public.categories FOR SELECT USING (true);
DROP POLICY IF EXISTS "Admin manages categories" ON public.categories;
CREATE POLICY "Admin manages categories" ON public.categories 
FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'))
WITH CHECK (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

-- PRODUCTS
DROP POLICY IF EXISTS "Products viewable by all" ON public.products;
CREATE POLICY "Products viewable by all" ON public.products FOR SELECT USING (true);
DROP POLICY IF EXISTS "Admin manages products" ON public.products;
CREATE POLICY "Admin manages products" ON public.products USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

-- VOUCHERS
DROP POLICY IF EXISTS "Vouchers viewable by all" ON public.vouchers;
CREATE POLICY "Vouchers viewable by all" ON public.vouchers FOR SELECT USING (is_active = true);
DROP POLICY IF EXISTS "Admin manages vouchers" ON public.vouchers;
CREATE POLICY "Admin manages vouchers" ON public.vouchers USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

-- ORDERS
DROP POLICY IF EXISTS "Users view own orders" ON public.orders;
CREATE POLICY "Users view own orders" ON public.orders FOR SELECT USING (auth.uid() = user_id OR EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));
DROP POLICY IF EXISTS "Public can insert orders" ON public.orders;
CREATE POLICY "Public can insert orders" ON public.orders FOR INSERT WITH CHECK (true);
DROP POLICY IF EXISTS "Admin manages orders" ON public.orders;
CREATE POLICY "Admin manages orders" ON public.orders FOR UPDATE USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

-- COMMISSION HISTORY
DROP POLICY IF EXISTS "Users view own commissions" ON public.commission_history;
CREATE POLICY "Users view own commissions" ON public.commission_history FOR SELECT USING (auth.uid() = affiliate_id);
DROP POLICY IF EXISTS "Admin manages commissions" ON public.commission_history;
CREATE POLICY "Admin manages commissions" ON public.commission_history USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

-- WITHDRAWALS
DROP POLICY IF EXISTS "Users view own withdrawals" ON public.withdrawals;
CREATE POLICY "Users view own withdrawals" ON public.withdrawals FOR SELECT USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users insert withdrawals" ON public.withdrawals;
CREATE POLICY "Users insert withdrawals" ON public.withdrawals FOR INSERT WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "Admin manages withdrawals" ON public.withdrawals;
CREATE POLICY "Admin manages withdrawals" ON public.withdrawals USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

-- SETTINGS
DROP POLICY IF EXISTS "Settings viewable by all" ON public.settings;
CREATE POLICY "Settings viewable by all" ON public.settings FOR SELECT USING (true);
DROP POLICY IF EXISTS "Admin manages settings" ON public.settings;
CREATE POLICY "Admin manages settings" ON public.settings USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));

-- 5. REUSABLE FUNCTIONS & TRIGGERS

-- Function to safely update user balance (Defender)
CREATE OR REPLACE FUNCTION public.increment_balance(user_id UUID, amount NUMERIC)
RETURNS VOID AS $$
BEGIN
  UPDATE public.profiles
  SET balance = COALESCE(balance, 0) + amount
  WHERE id = user_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Trigger to create profile automatically on Auth sign up
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
DECLARE
  user_count INT;
  target_role TEXT;
  base_code TEXT;
  new_code TEXT;
BEGIN
  -- Count existing profiles to see if this is the first user
  SELECT count(*) INTO user_count FROM public.profiles;
  
  IF user_count = 0 THEN
    target_role := 'admin';
  ELSE
    target_role := 'user';
  END IF;

  -- Generate a base affiliate code from name or email
  base_code := UPPER(REGEXP_REPLACE(COALESCE(new.raw_user_meta_data->>'full_name', SPLIT_PART(new.email, '@', 1)), '[^a-zA-Z0-9]', '', 'g'));
  IF base_code = '' OR base_code IS NULL THEN
    base_code := 'USER';
  END IF;
  base_code := SUBSTRING(base_code, 1, 8);
  new_code := base_code || FLOOR(RANDOM() * 900 + 100)::TEXT;

  INSERT INTO public.profiles (id, email, full_name, role, affiliate_code)
  VALUES (
    new.id, 
    new.email, 
    COALESCE(new.raw_user_meta_data->>'full_name', SPLIT_PART(new.email, '@', 1)), 
    target_role,
    new_code
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN new;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Bind trigger to auth.users table
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE PROCEDURE public.handle_new_user();

-- =========================================================
-- END OF SCHEMA
-- =========================================================
