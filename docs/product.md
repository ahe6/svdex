# SVDEX product and code map

SVDEX uses Discourse for accounts, topics, permissions and moderation. Its themes
provide the interface. Its server plugin validates data and manages private
records. To review a feature, open it in the environment you are reviewing and
follow the matching code path below. Confirm any uncertain behavior with a
focused check.

| Area | Where to look |
| --- | --- |
| Header, sidebar and feed navigation | [Sidebar initializer](../frontend/discourse-sidebar/javascripts/discourse/api-initializers/svdex-sidebar.gjs), [feed views](../frontend/discourse-interface/javascripts/discourse/lib/svdex-feed-views.js), [discovery navigation](../frontend/discourse-interface/javascripts/discourse/integrations/svdex-discovery-navigation.gjs) |
| Offerings and Events | [Theme integrations](../frontend/discourse-interface/javascripts/discourse/integrations/), [server feed rules](../deploy/discourse/plugins/discourse-svdex/lib/discourse_svdex/feed_views.rb), [catalog query and counts](../deploy/discourse/plugins/discourse-svdex/lib/discourse_svdex/topic_discovery.rb) |
| Companies, Funds and People | [Theme components](../frontend/discourse-interface/javascripts/discourse/components/), [server controllers](../deploy/discourse/plugins/discourse-svdex/app/controllers/discourse_svdex/), [local independent-profile experiment](independent-company-prototype.md) |
| Public Interest topics | [Category and tags](../deploy/discourse/configure-interest.rb), [composer entry points](../frontend/discourse-interface/javascripts/discourse/lib/svdex-interest-topics.js) |
| Private interest history, bids and access | [Plugin routes](../deploy/discourse/plugins/discourse-svdex/config/routes.rb), [financial validation](../deploy/discourse/plugins/discourse-svdex/lib/discourse_svdex/financial_submissions.rb), [capacity reviews](interest-verification.md) |
| Content and public exports | [Directory files](../directory/README.md), [content import](public-content-sync.md), [guest dataset exporter](public-dataset.md) |
| UI and server verification | [Browser scenarios](../test/browser/navigation.spec.js), [native check runner](../scripts/check-discourse-local.sh) |

Companies is the landing page. The primary navigation is Companies, Funds,
People, Programs, Events, and Updates. Messages is available through the header icon and the
mobile menu. Discussion and the Categories directory keep their direct links.
On desktop, catalog filters live in the sidebar. Mobile offers compact
page controls for the same actions.

Companies and Funds each have All and Offerings views, followed by My Listings
for signed-in members. Fund profiles link to their managers, and manager profiles
link to their listed funds. Both My Listings tabs show the member’s bids, asks,
and offerings together. Each section previews three entries and links to its full list.
Programs lists SVDEX programs and links to the SVX Accelerator application.
Signed-in applicants submit a private Discourse message to staff.
Updates has a Latest
view ordered by publication and a signed-in Following view based on Discourse tag
subscriptions. Events has Upcoming, Past, and a signed-in My Events view for
events the member hosts or has RSVP’d Going to. The list filters by public event
location. The Funds directory filters by strategy and shows public buy interest
and market activity. Members can post nonbinding bids from a fund profile.
Market bids and asks require a USD amount. Asks require a resale exemption,
and the Section 4(a)(7) option uses the restricted Private asks category.
Public indications link to the company and contribute to
outstanding totals while open. Message opens a native direct-message
draft with listing context. Historical private topics remain available
through native Messages history.

Offerings has a native restricted child category for approved members.
The public Request access notice links to onboarding. The restricted
category and its listings are discoverable only for people with access.
Products and Pre-sales have been retired from setup, navigation, and catalog
publishing. Existing forum posts and replies stay in Discourse.

Discourse category and group permissions control private access. The plugin
owns financial validation, record ownership and aggregate disclosure. Use local
fixtures when checking those flows. The public dataset is produced from guest
responses, while reviewed directory files are inputs to the separate catalog
import workflow.

See the [backlog](review-backlog.md) for open design decisions and the
[historical notes](history/README.md) for prior designs and validation.
