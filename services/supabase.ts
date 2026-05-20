
import { createClient, SupabaseClient } from '@supabase/supabase-js';
import { SupabaseConfig } from '../types';

const CONFIG_KEY = 'digitalstore_supabase_config';

export const getStoredConfig = (): SupabaseConfig | null => {
  // 1. Check Environment Variables first (For Vercel Production)
  const env = (import.meta as any).env;
  const envUrl = env?.VITE_SUPABASE_URL;
  const envKey = env?.VITE_SUPABASE_ANON_KEY;

  if (envUrl && envKey) {
     return { url: envUrl, anonKey: envKey };
  }

  // 2. Check Local Storage (For Manual Setup)
  const stored = localStorage.getItem(CONFIG_KEY);
  return stored ? JSON.parse(stored) : null;
};

export const saveConfig = (config: SupabaseConfig) => {
  localStorage.setItem(CONFIG_KEY, JSON.stringify(config));
};

export const resetConfig = () => {
  localStorage.removeItem(CONFIG_KEY);
};

let supabase: SupabaseClient | null = null;
let currentUrl: string | null = null;
let currentKey: string | null = null;

// Function to initialize or re-initialize the client
export const initSupabase = () => {
  const config = getStoredConfig();
  
  // If the config is the same as already initialized, reuse the instance
  if (supabase && config?.url === currentUrl && config?.anonKey === currentKey) {
    return supabase;
  }

  if (config && config.url && config.anonKey && config.url.trim().startsWith('http')) {
    try {
      currentUrl = config.url;
      currentKey = config.anonKey;
      
      supabase = createClient(config.url, config.anonKey, {
        auth: {
          autoRefreshToken: true,
          persistSession: true,
          detectSessionInUrl: true,
          flowType: 'pkce',
          storageKey: 'digitalstore_supabase_auth',
          storage: window.localStorage,
          debug: false
        },
        global: {
          headers: { 'x-application-name': 'digital-store-pro' }
        },
        db: {
          schema: 'public'
        }
      });
    } catch (e) {
      console.error("Failed to initialize Supabase", e);
      supabase = null;
    }
  } else {
    supabase = null;
    currentUrl = null;
    currentKey = null;
  }
  return supabase;
};

initSupabase();

export const getSupabase = () => {
  if (!supabase) {
    const client = initSupabase();
    if (!client) {
      console.warn("Supabase client is not initialized. Please check your VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY.");
    }
    return client;
  }
  return supabase;
};

export const GUEST_ORDER_MIGRATION_SQL = `ALTER TABLE orders ADD COLUMN IF NOT EXISTS guest_info JSONB;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS subtotal NUMERIC;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS discount_amount NUMERIC;`;

export const BANK_MIGRATION_SQL = `ALTER TABLE profiles ADD COLUMN IF NOT EXISTS bank_name TEXT;
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS bank_number TEXT;
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS bank_holder TEXT;`;

export const HISTORY_MIGRATION_SQL = `CREATE TABLE IF NOT EXISTS commission_history (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  affiliate_id UUID REFERENCES profiles(id),
  order_id UUID REFERENCES orders(id),
  amount NUMERIC NOT NULL,
  source_buyer TEXT,
  products TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);`;

export const COST_PRICE_MIGRATION_SQL = `ALTER TABLE products ADD COLUMN IF NOT EXISTS cost_price NUMERIC DEFAULT 0;`;

export const SOURCE_CODE_MIGRATION_SQL = `ALTER TABLE products ADD COLUMN IF NOT EXISTS framework TEXT;
ALTER TABLE products ADD COLUMN IF NOT EXISTS database_tech TEXT;
ALTER TABLE products ADD COLUMN IF NOT EXISTS cms_deployment TEXT;
ALTER TABLE products ADD COLUMN IF NOT EXISTS demo_url TEXT;
ALTER TABLE products ADD COLUMN IF NOT EXISTS support_duration TEXT;`;

export const WITHDRAWAL_MIGRATION_SQL = `CREATE TABLE IF NOT EXISTS public.withdrawals (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  user_id UUID REFERENCES public.profiles(id) NOT NULL,
  amount NUMERIC NOT NULL,
  status TEXT DEFAULT 'pending',
  bank_info TEXT,
  admin_note TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL,
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

ALTER TABLE public.withdrawals ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users view own withdrawals" ON public.withdrawals;
CREATE POLICY "Users view own withdrawals" ON public.withdrawals FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert withdrawals" ON public.withdrawals;
CREATE POLICY "Users can insert withdrawals" ON public.withdrawals FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Admin manages all withdrawals" ON public.withdrawals;
CREATE POLICY "Admin manages all withdrawals" ON public.withdrawals USING (EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin'));
`;

export const VOUCHER_MIGRATION_SQL = `CREATE TABLE IF NOT EXISTS vouchers (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  code TEXT NOT NULL UNIQUE,
  discount_type TEXT NOT NULL,
  discount_value NUMERIC NOT NULL,
  product_id UUID REFERENCES public.products(id),
  is_active BOOLEAN DEFAULT true,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);
ALTER TABLE vouchers ADD COLUMN IF NOT EXISTS product_id UUID REFERENCES public.products(id);`;

export const CATEGORY_MIGRATION_SQL = `
-- 1. Pastikan ekstensi UUID tersedia
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 2. Buat tabel categories jika belum ada
CREATE TABLE IF NOT EXISTS public.categories (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  name TEXT NOT NULL,
  slug TEXT NOT NULL UNIQUE,
  is_active BOOLEAN DEFAULT true,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT timezone('utc'::text, now()) NOT NULL
);

-- 3. Tambahkan kolom relasi ke tabel produk jika belum ada
DO $$ 
BEGIN 
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='products' AND column_name='category_id') THEN
    ALTER TABLE public.products ADD COLUMN category_id UUID REFERENCES public.categories(id);
  END IF;
END $$;

-- 4. Aktifkan Keamanan Tingkat Baris (RLS)
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;

-- 5. Kebijakan: Semua orang bisa melihat kategori aktif
DROP POLICY IF EXISTS "Categories viewable by all" ON public.categories;
CREATE POLICY "Categories viewable by all" ON public.categories FOR SELECT USING (true);

-- 6. Kebijakan: Admin (atau email Anda) bisa melakukan apa saja
DROP POLICY IF EXISTS "Admin manages categories" ON public.categories;
CREATE POLICY "Admin manages categories" ON public.categories 
FOR ALL 
TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.profiles 
    WHERE profiles.id = auth.uid() 
    AND profiles.role = 'admin'
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.profiles 
    WHERE profiles.id = auth.uid() 
    AND profiles.role = 'admin'
  )
);
`;

export const FIX_AFFILIATE_AND_QRIS_SQL = `-- No specific fix needed if using full schema, but keeping for compatibility
SELECT 1;`;

export const FULL_SQL_SCHEMA = `
-- Digital Store - Consolidated Idempotent Schema
-- 1. EXTENSIONS
create extension if not exists "uuid-ossp";

-- 2. TABLES
create table if not exists public.profiles (
  id uuid references auth.users not null primary key,
  email text,
  role text default 'user',
  full_name text,
  affiliate_code text unique,
  referred_by text,
  phone text,
  balance numeric default 0,
  bank_name text,
  bank_number text,
  bank_holder text,
  created_at timestamp with time zone default timezone('utc'::text, now()) not null
);

create table if not exists public.categories (
  id uuid default uuid_generate_v4() primary key,
  name text not null,
  slug text not null unique,
  is_active boolean default true,
  created_at timestamp with time zone default timezone('utc'::text, now()) not null
);

create table if not exists public.products (
  id uuid default uuid_generate_v4() primary key,
  name text not null,
  description text,
  price numeric not null,
  discount_price numeric,
  cost_price numeric default 0, 
  category text,
  category_id uuid references public.categories(id),
  image_url text,
  file_url text,
  framework text,
  database_tech text,
  cms_deployment text,
  demo_url text,
  support_duration text,
  is_active boolean default true,
  created_at timestamp with time zone default timezone('utc'::text, now()) not null
);

create table if not exists public.vouchers (
  id uuid default uuid_generate_v4() primary key,
  code text not null unique,
  discount_type text not null, 
  discount_value numeric not null,
  product_id uuid references public.products(id),
  is_active boolean default true,
  created_at timestamp with time zone default timezone('utc'::text, now()) not null
);

create table if not exists public.orders (
  id uuid default uuid_generate_v4() primary key,
  user_id uuid references public.profiles(id),
  total_amount numeric not null,
  subtotal numeric,
  discount_amount numeric default 0,
  voucher_code text,
  status text default 'pending', 
  commission_paid boolean default false,
  payment_method text,
  payment_proof text,
  items jsonb,
  guest_info jsonb, 
  created_at timestamp with time zone default timezone('utc'::text, now()) not null
);

create table if not exists public.commission_history (
  id uuid default uuid_generate_v4() primary key,
  affiliate_id uuid references public.profiles(id),
  order_id uuid references public.orders(id),
  amount numeric not null,
  source_buyer text,
  products text,
  created_at timestamp with time zone default timezone('utc'::text, now()) not null
);

create table if not exists public.withdrawals (
  id uuid default uuid_generate_v4() primary key,
  user_id uuid references public.profiles(id),
  amount numeric not null,
  status text default 'pending',
  bank_info text,
  admin_note text,
  created_at timestamp with time zone default timezone('utc'::text, now()) not null,
  updated_at timestamp with time zone default timezone('utc'::text, now()) not null
);

create table if not exists public.settings (
  key text primary key,
  value jsonb
);

-- 3. COLUMN UPDATES (Safely add if missing)
DO $$ 
BEGIN 
  -- Profiles
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='profiles' AND column_name='bank_name') THEN
    ALTER TABLE public.profiles ADD COLUMN bank_name TEXT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='profiles' AND column_name='bank_number') THEN
    ALTER TABLE public.profiles ADD COLUMN bank_number TEXT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='profiles' AND column_name='bank_holder') THEN
    ALTER TABLE public.profiles ADD COLUMN bank_holder TEXT;
  END IF;

  -- Products
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='products' AND column_name='cost_price') THEN
    ALTER TABLE public.products ADD COLUMN cost_price NUMERIC DEFAULT 0;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='products' AND column_name='category_id') THEN
    ALTER TABLE public.products ADD COLUMN category_id UUID REFERENCES public.categories(id);
  END IF;
  
  -- Source Code Fields
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='products' AND column_name='framework') THEN
    ALTER TABLE public.products ADD COLUMN framework TEXT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='products' AND column_name='database_tech') THEN
    ALTER TABLE public.products ADD COLUMN database_tech TEXT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='products' AND column_name='cms_deployment') THEN
    ALTER TABLE public.products ADD COLUMN cms_deployment TEXT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='products' AND column_name='demo_url') THEN
    ALTER TABLE public.products ADD COLUMN demo_url TEXT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='products' AND column_name='support_duration') THEN
    ALTER TABLE public.products ADD COLUMN support_duration TEXT;
  END IF;

  -- Orders
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='orders' AND column_name='guest_info') THEN
    ALTER TABLE public.orders ADD COLUMN guest_info JSONB;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='orders' AND column_name='subtotal') THEN
    ALTER TABLE public.orders ADD COLUMN subtotal NUMERIC;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='orders' AND column_name='discount_amount') THEN
    ALTER TABLE public.orders ADD COLUMN discount_amount NUMERIC DEFAULT 0;
  END IF;

  -- Vouchers
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='vouchers' AND column_name='product_id') THEN
    ALTER TABLE public.vouchers ADD COLUMN product_id UUID REFERENCES public.products(id);
  END IF;
END $$;

-- 4. SECURITY (RLS)
alter table public.profiles enable row level security;
alter table public.categories enable row level security;
alter table public.products enable row level security;
alter table public.vouchers enable row level security;
alter table public.orders enable row level security;
alter table public.commission_history enable row level security;
alter table public.withdrawals enable row level security;
alter table public.settings enable row level security;

-- 5. POLICIES
-- Profiles
drop policy if exists "Profiles viewable by users" on public.profiles;
create policy "Profiles viewable by users" on public.profiles for select using (true);
drop policy if exists "Profiles updateable by owners" on public.profiles;
create policy "Profiles updateable by owners" on public.profiles for update using (auth.uid() = id);
drop policy if exists "Profiles insertable by auth" on public.profiles;
create policy "Profiles insertable by auth" on public.profiles for insert with check (auth.uid() = id);

-- Categories
drop policy if exists "Categories viewable by all" on public.categories;
create policy "Categories viewable by all" on public.categories for select using (true);
drop policy if exists "Admin manages categories" on public.categories;
create policy "Admin manages categories" on public.categories 
for all to authenticated
using (exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'))
with check (exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'));

-- Products
drop policy if exists "Products viewable by all" on public.products;
create policy "Products viewable by all" on public.products for select using (true);
drop policy if exists "Admin manages products" on public.products;
create policy "Admin manages products" on public.products using (exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'));

-- Vouchers
drop policy if exists "Vouchers viewable by all" on public.vouchers;
create policy "Vouchers viewable by all" on public.vouchers for select using (is_active = true);
drop policy if exists "Admin manages vouchers" on public.vouchers;
create policy "Admin manages vouchers" on public.vouchers using (exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'));

-- Orders
drop policy if exists "Users view own orders" on public.orders;
create policy "Users view own orders" on public.orders for select using (auth.uid() = user_id);
drop policy if exists "Public can insert orders" on public.orders;
create policy "Public can insert orders" on public.orders for insert with check (true);
drop policy if exists "Admin manages orders" on public.orders;
create policy "Admin manages orders" on public.orders using (exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'));

-- Commission History
drop policy if exists "Users view own commissions" on public.commission_history;
create policy "Users view own commissions" on public.commission_history for select using (auth.uid() = affiliate_id);
drop policy if exists "Admin manages commissions" on public.commission_history;
create policy "Admin manages commissions" on public.commission_history using (exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'));

-- Withdrawals
drop policy if exists "Users view own withdrawals" on public.withdrawals;
create policy "Users view own withdrawals" on public.withdrawals for select using (auth.uid() = user_id);
drop policy if exists "Users insert withdrawals" on public.withdrawals;
create policy "Users insert withdrawals" on public.withdrawals for insert with check (auth.uid() = user_id);
drop policy if exists "Admin manages withdrawals" on public.withdrawals;
create policy "Admin manages withdrawals" on public.withdrawals using (exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'));

-- Settings
drop policy if exists "Settings viewable by all" on public.settings;
create policy "Settings viewable by all" on public.settings for select using (true);
drop policy if exists "Admin manages settings" on public.settings;
create policy "Admin manages settings" on public.settings using (exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'));

-- 6. FUNCTIONS & TRIGGERS
create or replace function public.increment_balance(user_id uuid, amount numeric)
returns void as $$
begin
  update public.profiles
  set balance = coalesce(balance, 0) + amount
  where id = user_id;
end;
$$ language plpgsql security definer;

create or replace function public.handle_new_user()
returns trigger as $$
begin
  insert into public.profiles (id, email, full_name, role)
  values (new.id, new.email, new.raw_user_meta_data->>'full_name', 'user')
  on conflict (id) do nothing;
  return new;
end;
$$ language plpgsql security definer;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();
`;;

/**
 * SQL SCHEMA Alias for compatibility
 */
export const SQL_SCHEMA = FULL_SQL_SCHEMA;
