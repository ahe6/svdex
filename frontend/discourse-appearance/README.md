# SVDEX Discourse appearance

SVDEX uses native Discourse Light/Dark palettes, controls, menus, tables, profile
components and responsive behavior. Presentation belongs in the Appearance,
Interface and Sidebar themes; no Discourse core files are patched.

The main navigation shows Companies, Funds, Events, People and Updates.
Companies is the landing page. Updates shows Latest by publication date and
Following for signed-in members. Desktop directory actions, search and filters
sit in the sidebar.
The mobile company toolbar labels the Buy and Sell controls Indicate interest.
The Events sidebar holds the list and calendar switch.

Both Overview routes share a native tag/category directory layout. Desktop has
tags and categories side by side; mobile puts categories before tags. Their
controllers provide different category scopes. The directory template does not
change category permissions.

Desktop offering rows use the instrument-aware Terms column; other topic rows
retain native participant avatars. Mobile uses compact self-describing financial
text and the original-poster identity block. My Listings is the last Companies
view for signed-in members. My Events is the last Events view for signed-in members.

The theme uses a stable desktop scrollbar gutter and avoids duplicate scroll-lock
compensation. Wordmark sizing/alignment is a scoped adjustment; core owns the
hamburger and sidebar placement. Styling changes should remain scoped so ordinary
Discourse screens retain native sizes and behavior.

Install locally with `scripts/discourse-local.sh appearance`; it imports Sidebar
and Interface as well as the parent theme/branding. Theme-only component updates
can use `theme`. Both remain guarded to localhost:4080. Production uses the
paired preserving release procedure.

See [product and code map](../../docs/product.md),
[maintenance](../../docs/discourse-maintenance.md) and
[company/fund data](../../deploy/discourse/company-directory.md) for the current
source and permission boundaries.
