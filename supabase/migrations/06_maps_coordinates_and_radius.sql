-- Free maps (OpenStreetMap): kitchen pin + customer address pin, radius enforced on the server.
alter table public.seller_profiles add column lat double precision, add column lng double precision;
-- (customer_addresses already has lat/lng from migration 01)

create function public.distance_km(lat1 double precision, lng1 double precision, lat2 double precision, lng2 double precision)
returns double precision language sql immutable set search_path = public as $f$
  select 2 * 6371 * asin(sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2) + cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lng2 - lng1) / 2), 2)));
$f$;
grant execute on function public.distance_km(double precision, double precision, double precision, double precision) to authenticated;

-- create_order is re-created in 07 with the radius check AND the opening-hours check.
