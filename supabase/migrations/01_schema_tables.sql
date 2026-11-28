create extension if not exists pgcrypto;

create type public.user_role as enum ('customer','seller','admin');
create type public.account_status as enum ('active','suspended');
create type public.approval_status as enum ('submitted','under_review','approved','rejected','suspended');
create type public.order_status as enum ('pending','accepted','preparing','ready_for_pickup','out_for_delivery','completed','rejected','cancelled');
create type public.fulfilment_type as enum ('delivery','pickup');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '' check (length(full_name) <= 120),
  email text,
  phone text not null default '' check (length(phone) <= 30),
  role public.user_role not null default 'customer',
  account_status public.account_status not null default 'active',
  avatar_path text,
  created_at timestamptz not null default now()
);

create table public.app_settings (
  id int primary key default 1 check (id = 1),
  commission_percent numeric(5,2) not null default 10 check (commission_percent between 0 and 100),
  support_phone text not null default '',
  support_email text not null default '',
  launch_city text not null default 'Pir Mahal',
  seller_signup_open boolean not null default true,
  ordering_open boolean not null default true
);

create table public.seller_profiles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles(id) on delete cascade,
  business_name text not null check (length(business_name) between 2 and 100),
  description text not null default '' check (length(description) <= 600),
  address text not null default '' check (length(address) <= 250),
  neighbourhood text not null default '',
  profile_path text,
  cover_path text,
  categories text[] not null default '{}',
  approval_status public.approval_status not null default 'submitted',
  open_status boolean not null default true,
  opens_at time not null default '09:00',
  closes_at time not null default '22:00',
  delivery_enabled boolean not null default true,
  pickup_enabled boolean not null default true,
  max_radius_km numeric(5,1) not null default 5 check (max_radius_km between 0 and 100),
  rating_avg numeric(3,2) not null default 0,
  rating_count int not null default 0,
  created_at timestamptz not null default now()
);

create table public.seller_applications (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.seller_profiles(id) on delete cascade,
  submitted_details jsonb not null default '{}',
  review_status public.approval_status not null default 'submitted',
  reviewed_by uuid references public.profiles(id),
  review_note text not null default '',
  submitted_at timestamptz not null default now(),
  reviewed_at timestamptz
);

create table public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (length(name) between 2 and 60),
  emoji text not null default '',
  image_path text,
  active boolean not null default true,
  display_order int not null default 0
);

create table public.food_items (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.seller_profiles(id) on delete cascade,
  category_id uuid references public.categories(id) on delete set null,
  name text not null check (length(name) between 2 and 100),
  description text not null default '' check (length(description) <= 600),
  price numeric(10,2) not null check (price >= 0 and price <= 1000000),
  image_path text,
  video_path text,
  is_available boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.seller_delivery_zones (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.seller_profiles(id) on delete cascade,
  zone_name text not null check (length(zone_name) between 2 and 60),
  areas text not null default '',
  fee numeric(10,2) not null check (fee >= 0 and fee <= 100000),
  active boolean not null default true
);

create table public.customer_addresses (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles(id) on delete cascade,
  label text not null default 'Home',
  address_text text not null check (length(address_text) between 3 and 250),
  neighbourhood text not null default '',
  landmark text not null default '',
  is_default boolean not null default false,
  lat double precision,
  lng double precision
);

create table public.favourites (
  customer_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('food','seller')),
  target_id uuid not null,
  created_at timestamptz not null default now(),
  primary key (customer_id, kind, target_id)
);

create table public.orders (
  id uuid primary key default gen_random_uuid(),
  order_no bigint generated always as identity (start with 1001),
  customer_id uuid not null references public.profiles(id),
  seller_id uuid not null references public.seller_profiles(id),
  status public.order_status not null default 'pending',
  fulfilment public.fulfilment_type not null,
  address_snapshot jsonb,
  zone_name text,
  customer_name text not null default '',
  customer_phone text not null default '',
  notes text not null default '' check (length(notes) <= 300),
  food_subtotal numeric(12,2) not null,
  delivery_fee numeric(10,2) not null default 0,
  total numeric(12,2) not null,
  payment_method text not null default 'cash',
  payment_status text not null default 'unpaid' check (payment_status in ('unpaid','paid')),
  commission_rate_snapshot numeric(5,2) not null,
  commission_amount numeric(12,2) not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index on public.orders(customer_id, created_at desc);
create index on public.orders(seller_id, created_at desc);

create table public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  food_item_id uuid references public.food_items(id) on delete set null,
  item_name_snapshot text not null,
  unit_price_snapshot numeric(10,2) not null,
  quantity int not null check (quantity between 1 and 50),
  line_total numeric(12,2) not null
);
create index on public.order_items(order_id);

create table public.order_status_history (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  old_status public.order_status,
  new_status public.order_status not null,
  changed_by uuid references public.profiles(id),
  reason text not null default '',
  created_at timestamptz not null default now()
);
create index on public.order_status_history(order_id, created_at);

create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.orders(id) on delete cascade,
  customer_id uuid not null references public.profiles(id),
  seller_id uuid not null references public.seller_profiles(id),
  seller_user_id uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id),
  message_text text not null check (length(trim(message_text)) between 1 and 1000),
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index on public.messages(conversation_id, created_at);

create table public.reviews (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.orders(id) on delete cascade,
  customer_id uuid not null references public.profiles(id),
  seller_id uuid not null references public.seller_profiles(id),
  rating int not null check (rating between 1 and 5),
  review_text text not null default '' check (length(review_text) <= 800),
  moderation_status text not null default 'visible' check (moderation_status in ('visible','hidden','flagged')),
  created_at timestamptz not null default now()
);

create table public.commission_ledger (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.seller_profiles(id),
  order_id uuid not null unique references public.orders(id),
  commission_amount numeric(12,2) not null,
  status text not null default 'accrued' check (status in ('accrued','settled')),
  created_at timestamptz not null default now()
);

create table public.commission_settlements (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.seller_profiles(id),
  amount numeric(12,2) not null check (amount > 0),
  received_at date not null default current_date,
  recorded_by_admin uuid not null references public.profiles(id),
  reference_note text not null default '',
  created_at timestamptz not null default now()
);
create unique index commission_settlements_ref_unique on public.commission_settlements(seller_id, reference_note) where reference_note <> '';

create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id),
  target_type text not null check (target_type in ('order','seller','review','listing','customer')),
  target_id uuid,
  reason text not null check (length(reason) between 3 and 80),
  details text not null default '' check (length(details) <= 800),
  status text not null default 'open' check (status in ('open','in_review','resolved','dismissed')),
  reviewed_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  type text not null,
  title text not null,
  body text not null default '',
  related_id uuid,
  is_read boolean not null default false,
  created_at timestamptz not null default now(),
  pushed_at timestamptz
);
create index on public.notifications(user_id, created_at desc);

create table public.device_tokens (
  token text primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  platform text not null default 'android',
  updated_at timestamptz not null default now()
);
create index on public.device_tokens(user_id);

alter table public.profiles enable row level security;
alter table public.app_settings enable row level security;
alter table public.seller_profiles enable row level security;
alter table public.seller_applications enable row level security;
alter table public.categories enable row level security;
alter table public.food_items enable row level security;
alter table public.seller_delivery_zones enable row level security;
alter table public.customer_addresses enable row level security;
alter table public.favourites enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.order_status_history enable row level security;
alter table public.conversations enable row level security;
alter table public.messages enable row level security;
alter table public.reviews enable row level security;
alter table public.commission_ledger enable row level security;
alter table public.commission_settlements enable row level security;
alter table public.reports enable row level security;
alter table public.notifications enable row level security;
alter table public.device_tokens enable row level security;

insert into public.app_settings (id) values (1);
insert into public.categories (name, emoji, display_order) values
 ('Homemade Meals','🍲',1),('Biryani and Rice','🍛',2),('Fast Food','🍔',3),('Snacks','🥟',4),('Bakery Items','🥐',5),
 ('Cakes and Desserts','🍰',6),('Traditional Food','🫓',7),('Healthy Food','🥗',8),('Beverages','🥤',9);
