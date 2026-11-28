# HomeCrave - Figma design plan

Source: `HomeCrave_Requirements_Document.pdf` v1.0 (Pir Mahal, Android, Flutter + Supabase).

## Design system (section 18 of the requirements)
| Token | Hex | Use |
|---|---|---|
| Cream | `#FFF8EE` | Screen backgrounds |
| Terracotta | `#D96B3B` | Primary buttons, selected nav, highlights |
| Herb Green | `#527A52` | Available, success, positive status |
| Dark Brown | `#302B27` | Headings and body text |
| White | `#FFFFFF` | Cards, inputs |

Extra neutral tints (derived, same family): Terracotta tint `#FBE9E1`, Green tint `#E6EEE6`, Border `#EADFCF`, Muted text `#7A6F66`. Warning (pending) `#C98A1B`, Error `#B3402A`.
Type: Nunito (rounded, friendly). Rounded cards (16 px), simple layouts, food photography, few animations.

## Screens (Phone 390 x 844)
**Common:** Splash, Login, Register (customer / seller choice), Forgot password.

**Customer** (bottom nav: Home, Search, Orders, Favourites, Profile)
1. Home (logo, search, categories, featured, popular, home chefs, banner)
2. Search + results (food and sellers)
3. Category list
4. Seller storefront (cover, rating, hours, delivery/pickup, menu)
5. Food details (picture/video, price, add)
6. Cart (single seller rule)
7. Checkout (delivery/pickup, address, notes, cash)
8. Order placed
9. Orders list + order details (status timeline, cancel while Pending)
10. Chat with seller
11. Write review
12. Favourites
13. Profile, edit profile, saved addresses, notifications

**Seller** (bottom nav: Dashboard, Orders, Menu, Messages, Profile)
1. Seller registration form + "waiting for approval" screen
2. Dashboard (orders, sales, commission, outstanding)
3. Orders list + order details (accept/reject, status buttons)
4. Menu list + add/edit food item (picture, video, availability)
5. Delivery and pickup settings (zones, fees)
6. Business profile (pictures, hours, open/closed)
7. Sales and commission (ledger, settlements)
8. Messages + chat

**Admin** (private login; Dashboard, Seller Requests, Customers, Orders, Categories, Commission, Reports, Settings)
1. Dashboard
2. Seller requests + review (approve / reject / suspend)
3. Customers list
4. Orders monitor
5. Categories (add, edit, reorder)
6. Commission (percentage, balances, record settlement)
7. Reports and complaints
8. Settings

## Next steps
1. Figma file with Brand Kit page + components.
2. Customer, Seller, Admin pages.
3. Approval, then Flutter build module by module (auth first), then the Supabase schema.
