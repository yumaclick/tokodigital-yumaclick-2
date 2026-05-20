-- 1. EXTENSIONS
create extension if not exists "uuid-ossp";

-- 2. PROFILES TABLE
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

-- 3. PRODUCTS TABLE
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
  is_active boolean default true,
  created_at timestamp with time zone default timezone('utc'::text, now()) not null
);

-- 4. VOUCHERS TABLE
create table if not exists public.vouchers (
  id uuid default uuid_generate_v4() primary key,
  code text not null unique,
  discount_type text not null, 
  discount_value numeric not null,
  is_active boolean default true,
  created_at timestamp with time zone default timezone('utc'::text, now()) not null
);

-- 5. ORDERS TABLE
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
  created_at timestamp with time zone default timezone('utc'::text, now()) not null,
  updated_at timestamp with time zone default timezone('utc'::text, now())
);

-- 6. COMMISSION HISTORY TABLE
create table if not exists public.commission_history (
  id uuid default uuid_generate_v4() primary key,
  affiliate_id uuid references public.profiles(id),
  order_id uuid references public.orders(id),
  amount numeric not null,
  source_buyer text,
  products text,
  created_at timestamp with time zone default timezone('utc'::text, now()) not null
);

-- 7. WITHDRAWALS TABLE
create table if not exists public.withdrawals (
  id uuid default uuid_generate_v4() primary key,
  user_id uuid references public.profiles(id) not null,
  amount numeric not null,
  bank_info text not null,
  status text default 'pending', 
  admin_note text,
  created_at timestamp with time zone default timezone('utc'::text, now()) not null,
  updated_at timestamp with time zone default timezone('utc'::text, now())
);

-- 8. SETTINGS TABLE
create table if not exists public.settings (
  key text primary key,
  value jsonb
);

-- 9. SECURITY (RLS)
alter table public.profiles enable row level security;
alter table public.categories enable row level security;
alter table public.products enable row level security;
alter table public.vouchers enable row level security;
alter table public.orders enable row level security;
alter table public.commission_history enable row level security;
alter table public.withdrawals enable row level security;
alter table public.settings enable row level security;

-- Policies
-- Categories
drop policy if exists "Categories viewable by all" on public.categories;
create policy "Categories viewable by all" on public.categories for select using (true);

drop policy if exists "Admin manages categories" on public.categories;
create policy "Admin manages categories" on public.categories 
for all to authenticated
using (exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'))
with check (exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'));
drop policy if exists "Profiles viewable by users" on public.profiles;
create policy "Profiles viewable by users" on public.profiles for select using (true);

drop policy if exists "Profiles updateable by owners" on public.profiles;
create policy "Profiles updateable by owners" on public.profiles for update using (auth.uid() = id);

drop policy if exists "Profiles insertable by auth" on public.profiles;
create policy "Profiles insertable by auth" on public.profiles for insert with check (auth.uid() = id);

drop policy if exists "Products viewable by all" on public.products;
create policy "Products viewable by all" on public.products for select using (true);

drop policy if exists "Admin manages products" on public.products;
create policy "Admin manages products" on public.products using (exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'));

drop policy if exists "Vouchers viewable by all" on public.vouchers;
create policy "Vouchers viewable by all" on public.vouchers for select using (is_active = true);

drop policy if exists "Admin manages vouchers" on public.vouchers;
create policy "Admin manages vouchers" on public.vouchers using (exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'));

drop policy if exists "Users view own orders" on public.orders;
create policy "Users view own orders" on public.orders for select using (auth.uid() = user_id);

drop policy if exists "Public can insert orders" on public.orders;
create policy "Public can insert orders" on public.orders for insert with check (true);

drop policy if exists "Admin manages orders" on public.orders;
create policy "Admin manages orders" on public.orders using (exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'));

drop policy if exists "Users view own commissions" on public.commission_history;
create policy "Users view own commissions" on public.commission_history for select using (auth.uid() = affiliate_id);

drop policy if exists "Admin manages commissions" on public.commission_history;
create policy "Admin manages commissions" on public.commission_history using (exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'));

drop policy if exists "Users view own withdrawals" on public.withdrawals;
create policy "Users view own withdrawals" on public.withdrawals for select using (auth.uid() = user_id);

drop policy if exists "Users can insert withdrawals" on public.withdrawals;
create policy "Users can insert withdrawals" on public.withdrawals for insert with check (auth.uid() = user_id);

drop policy if exists "Admin manages withdrawals" on public.withdrawals;
create policy "Admin manages withdrawals" on public.withdrawals using (exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'));

drop policy if exists "Settings viewable by all" on public.settings;
create policy "Settings viewable by all" on public.settings for select using (true);

drop policy if exists "Admin manages settings" on public.settings;
create policy "Admin manages settings" on public.settings using (exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'));

-- 10. FUNCTIONS & TRIGGERS
create or replace function increment_balance(user_id uuid, amount numeric)
returns void as $$
begin
  update public.profiles
  set balance = coalesce(balance, 0) + amount
  where id = user_id;
end;
$$ language plpgsql security definer;

create or replace function public.handle_new_user()
returns trigger as $$
declare
  user_count int;
  target_role text;
  base_code text;
  new_code text;
begin
  -- Search for total profiles to determine if first user
  -- We use security definer to bypass RLS for this count
  select count(*) into user_count from public.profiles;
  
  if user_count = 0 then
    target_role := 'admin';
  else
    target_role := 'user';
  end if;

  -- Generate a base affiliate code
  base_code := upper(regexp_replace(coalesce(new.raw_user_meta_data->>'full_name', split_part(new.email, '@', 1)), '[^a-zA-Z0-9]', '', 'g'));
  if base_code = '' or base_code is null then
    base_code := 'USER';
  end if;
  base_code := substring(base_code, 1, 8);
  new_code := base_code || floor(random() * 900 + 100)::text;
  
  insert into public.profiles (id, email, full_name, role, affiliate_code)
  values (new.id, new.email, new.raw_user_meta_data->>'full_name', target_role, new_code)
  on conflict (id) do update 
  set email = excluded.email,
      full_name = coalesce(public.profiles.full_name, excluded.full_name);
      
  return new;
end;
$$ language plpgsql security definer;

create or replace trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();
