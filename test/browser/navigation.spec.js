import { test, expect } from "@playwright/test";
import { execFileSync } from "node:child_process";

let categories;
test.beforeAll(async ({ request }) => {
  const response = await request.get("/site.json");
  expect(response.ok()).toBeTruthy();
  const site = await response.json();
  categories = site.categories;
  for (const slug of ["offerings", "discussion", "events", "topics", "interest", "company-updates", "feedback"]) {
    expect(categories.find(category => category.slug === slug), `Configured ${slug} category`).toBeTruthy();
  }
});
// Native directory/bootstrap endpoints limit one IP even across fresh guest
// contexts. Pace the suite instead of disabling limits or retrying app errors.
test.afterEach(async () => { await new Promise(resolve => setTimeout(resolve, 3000)); });
const categoryPath = slug => {
  const category = categories.find(item => item.slug === slug);
  return `/c/${slug}/${category.id}`;
};
async function visit(page, path) {
  // Fresh guest contexts share one loopback IP. Respect nginx throttling rather
  // than weakening the forum's rate limits or retrying arbitrary app failures.
  for (let attempt = 0; attempt < 3; attempt++) {
    const navigation = attempt === 0 ? await page.goto(path) : null;
    const response = navigation ?? await page.reload();
    if (response.status() !== 429) {
      expect(response.ok(), `Navigation to ${path}`).toBeTruthy();
      return;
    }
    const seconds = Number(response.headers()["retry-after"]);
    await new Promise(resolve => setTimeout(resolve, Number.isFinite(seconds) && seconds > 0 ? Math.min(seconds, 20) * 1000 : 15_000));
  }
  throw new Error(`Loopback rate limit prevented navigation to ${path}`);
}
async function ready(page) {
  await expect(page.locator(".d-header")).toBeVisible();
  await expect(page.locator(".loading-container:visible .spinner")).toHaveCount(0);
}
async function expectDirectoryRecord(section, record) {
  const retry = section.getByRole("button", { name: "Try again", exact: true });
  // The preview app exposes recovery if the local shared IP is throttled.
  await expect(async () => {
    if (await retry.isVisible()) await retry.click();
    await expect(record).toBeVisible({ timeout: 1_500 });
  }).toPass({ timeout: 10_000, intervals: [600, 1_200] });
}
async function fitsScreen(page) {
  const { width, scroll } = await page.evaluate(() => ({ width: innerWidth, scroll: document.documentElement.scrollWidth }));
  expect(scroll, "The page should not overflow horizontally").toBeLessThanOrEqual(width + 1);
}
async function expectCenteredFilterIcon(filter) {
  const icon = filter.locator(".d-icon-filter");
  await expect(icon).toBeVisible();
  const [buttonBox, iconBox] = await Promise.all([filter.boundingBox(), icon.boundingBox()]);
  expect(iconBox.x + iconBox.width / 2).toBeCloseTo(buttonBox.x + buttonBox.width / 2, 0);
  expect(iconBox.y + iconBox.height / 2).toBeCloseTo(buttonBox.y + buttonBox.height / 2, 0);
}
async function proof(page, info, name) {
  const layout = await page.locator(".list-controls .navigation-container, .directory-controls, #navigation-bar, .navigation-controls, #create-topic, .svdex-company-search-item, .svdex-company-application, .svdex-filter-trigger, .svdex-discovery-search").evaluateAll(elements => elements.map(element => {
    const rect = element.getBoundingClientRect();
    const css = getComputedStyle(element);
    return { classes: element.className, box: { x: rect.x, y: rect.y, width: rect.width, height: rect.height }, font: css.font, color: css.color, gap: css.gap };
  }).filter(item => item.box.width && item.box.height));
  await info.attach(`${name}-layout`, { body: JSON.stringify(layout, null, 2), contentType: "application/json" });
  await page.screenshot({ path: info.outputPath(`${name}.png`), animations: "disabled" });
  await info.attach(name, { path: info.outputPath(`${name}.png`), contentType: "image/png" });
}

for (const [label, path, location = ""] of [
  ["Add security", () => categoryPath("offerings")],
  ["New Topic", () => categoryPath("discussion"), " in Discussion"],
  ["New Topic", () => categoryPath("interest"), " in Interest"],
  ["New Event", () => categoryPath("events")],
]) {
  test(`guest ${label}${location} stays visible and opens /login directly`, async ({ page, isMobile }, info) => {
    const errors = [];
    page.on("pageerror", error => errors.push(error.message));
    await visit(page, path());
    await ready(page);
    const button = page.getByRole("button", { name: label, exact: true });
    await expect(button).toBeVisible();
    if (!["New Topic", "New post"].includes(label) && !isMobile && await page.locator("#d-sidebar").isVisible()) {
      await expect(page.locator("#d-sidebar").getByRole("button", { name: label, exact: true })).toBeVisible();
    }
    await fitsScreen(page);
    await proof(page, info, label.toLowerCase().replaceAll(" ", "-"));
    await button.click();
    await expect(page).toHaveURL(/\/login$/);
    await expect(page.getByRole("heading", { name: "Welcome back", exact: true })).toBeVisible();
    await expect(page.locator(".d-modal")).toHaveCount(0);
    expect(errors).toEqual([]);
  });
}

test("Events keeps desktop filters in the sidebar and simplifies the mobile toolbar", async ({ page, isMobile }, info) => {
  const typography = locator => locator.evaluate(element => {
    const style = getComputedStyle(element);
    return { size: parseFloat(style.fontSize), weight: style.fontWeight, lineHeight: parseFloat(style.lineHeight), color: style.color };
  });
  await visit(page, "/latest?svdex_topics=1");
  const feedRow = page.locator(".svdex-updates-list .topic-list-item:not(.pinned)").filter({ has: page.locator(".topic-excerpt:visible") }).first();
  const feedTitle = await typography(feedRow.locator(".raw-topic-link"));
  await expect(page.locator(".svdex-updates-list .svdex-event-poster")).toHaveCount(0);
  const feedPreview = isMobile ? null : await typography(feedRow.locator(".topic-excerpt"));
  const activityHeading = isMobile ? null : await typography(page.locator(".svdex-updates-activity-header"));
  await visit(page, categoryPath("events"));
  const toolbar = page.locator(".navigation-container").filter({ has: page.locator(".svdex-quick-listing") });
  await expect(toolbar.locator(".svdex-catalog-heading")).toHaveCount(0);
  const eventSidebar = page.getByRole("region", { name: "Event filters" });
  if (!isMobile && !await eventSidebar.isVisible()) await page.locator(".d-header").getByTitle("Sidebar", { exact: true }).click();
  const inSidebar = !isMobile && await eventSidebar.isVisible();
  const eventRows = page.locator(".svdex-events-topics .topic-list-body");
  const search = eventSidebar.getByRole("textbox", { name: "Search events" });
  const views = toolbar.locator("#navigation-bar");
  await expect(toolbar.locator(".svdex-quick-filter")).toHaveCount(0);
  if (isMobile) {
    await expect(toolbar.getByRole("button", { name: /^Filters/ })).toHaveCount(0);
    await expect(toolbar.getByRole("button", { name: "Search this page" })).toHaveCount(0);
  } else {
    await expect(eventSidebar).toBeVisible();
    await search.fill("Founder Roundtable on Early Financing");
    await search.press("Enter");
    await expect(page).toHaveURL(url => url.searchParams.get("search") === "Founder Roundtable on Early Financing");
    await expect(eventRows.getByRole("row")).toHaveCount(1);
    await expect(eventRows.getByRole("link", { name: "Founder Roundtable on Early Financing" })).toBeVisible();
    await search.fill("");
    await search.press("Enter");
    await expect(page).toHaveURL(url => !url.searchParams.has("search"));
    await expect(views.getByRole("link", { name: "Upcoming" })).toHaveAttribute("aria-current", "page");
    await views.getByRole("link", { name: "Past" }).click();
    await expect(page).toHaveURL(url => url.searchParams.get("svdex_view") === "past");
    await expect(views.getByRole("link", { name: "Past" })).toHaveAttribute("aria-current", "page");
    await views.getByRole("link", { name: "Upcoming" }).click();
    await expect(page).toHaveURL(url => !url.searchParams.has("svdex_view"));
  }
  const eventHeadings = page.locator(".svdex-events-topics .topic-list-header");
  const view = page.getByRole("navigation", { name: "Event view" });
  const openCalendar = view.getByRole("link", { name: "Calendar", exact: true });
  const openTopics = view.getByRole("link", { name: "List", exact: true });
  await expect(views).toBeVisible();
  await expect(eventHeadings.getByRole("columnheader", { name: isMobile ? "Event Going" : /^Event/ })).toBeVisible();
  const visibleHeadings = isMobile
    ? eventHeadings.locator(".svdex-event-agenda-headings")
    : eventHeadings;
  const heading = label => isMobile ? visibleHeadings.getByText(label, { exact: true }) : eventHeadings.getByRole("columnheader", { name: label, exact: true });
  for (const label of isMobile ? ["Event", "Going"] : ["Date", "Location", "Going"]) {
    await expect(heading(label)).toBeVisible();
    if (!isMobile) expect(await typography(heading(label))).toEqual(activityHeading);
  }
  await expect(eventSidebar.getByRole("heading", { name: "Filters", exact: true })).toHaveCount(0);
  await expect(views.getByRole("link", { name: "My Events", exact: true })).toHaveCount(0);
  await expect((inSidebar ? eventSidebar.getByRole("region", { name: "View", exact: true }) : toolbar)
    .getByRole("navigation", { name: "Event view" })).toBeVisible();
  const newEvent = (inSidebar ? page.locator("#d-sidebar") : toolbar).getByRole("button", { name: "New Event", exact: true });
  await expect(newEvent).toBeVisible();
  if (inSidebar) {
    await expect(eventSidebar.getByRole("button", { name: "New Event", exact: true })).toHaveCount(0);
    await expect(toolbar.getByRole("navigation", { name: "Event view" })).toHaveCount(0);
    await expect(eventSidebar.getByRole("heading", { name: "View", exact: true })).toBeVisible();
  }
  await expect(eventHeadings.getByRole("button", { name: "New Event", exact: true })).toHaveCount(0);
  const sizes = await eventHeadings.getByRole("columnheader").evaluateAll(headers => headers.map(header => getComputedStyle(header).fontSize));
  expect(new Set(sizes).size).toBe(1);
  if (isMobile) {
    await expect(openTopics).toHaveCount(0);
    const [calendarBox, createBox] = await Promise.all([openCalendar.boundingBox(), newEvent.boundingBox()]);
    expect(calendarBox.y).toBeCloseTo(createBox.y, 0);
    expect(calendarBox.x).toBeLessThan(createBox.x);
  } else {
    await expect(openTopics).toHaveAttribute("aria-current", "page");
  }
  if (isMobile) {
    const agenda = eventRows.locator(".svdex-event-agenda").first();
    const time = agenda.locator("time");
    await expect(time).toHaveAttribute("datetime", /.+/);
    await expect(time).toHaveText(/, .+/);
    await expect(agenda.locator(".svdex-event-agenda-title")).toBeVisible();
    const [eventColumn, title, date] = await Promise.all([
      visibleHeadings.getByText("Event", { exact: true }).boundingBox(),
      agenda.locator(".svdex-event-agenda-title").boundingBox(),
      time.boundingBox(),
    ]);
    expect(title.x).toBeCloseTo(eventColumn.x, 0);
    expect(date.x).toBeCloseTo(title.x, 0);
    expect(date.y).toBeGreaterThanOrEqual(title.y + title.height);
    expect(date.y - title.y - title.height).toBeLessThanOrEqual(4);
    await expect(agenda.locator(".svdex-event-agenda-title + .svdex-event-agenda-meta")).toBeVisible();
  } else {
    await expect(eventRows.locator(".svdex-event-date time").first()).toBeVisible();
    const eventTime = eventRows.locator(".svdex-event-time").first();
    const eventDay = eventRows.locator(".svdex-event-day").first();
    await expect(eventDay).toHaveText(/,$/);
    const eventLocation = eventRows.locator(".svdex-event-location").first();
    for (const property of ["color", "font-size", "font-weight", "line-height"]) {
      const locationStyle = await eventLocation.evaluate((element, name) => getComputedStyle(element).getPropertyValue(name), property);
      await expect(eventDay).toHaveCSS(property, locationStyle);
      await expect(eventTime).toHaveCSS(property, locationStyle);
    }
    const [dayBox, timeBox] = await Promise.all([eventDay.boundingBox(), eventTime.boundingBox()]);
    expect(timeBox.x).toBeGreaterThanOrEqual(dayBox.x + dayBox.width);
    expect(Math.abs(timeBox.y + timeBox.height / 2 - dayBox.y - dayBox.height / 2)).toBeLessThan(3);
  }
  const community = eventRows.getByRole("row").filter({ has: page.getByRole("link", { name: "SVDEX Community Q&A", exact: true }) });
  const communityLink = community.getByRole("link", { name: "SVDEX Community Q&A", exact: true });
  const [unreadColor, readColor] = await communityLink.evaluate(link => {
    const row = link.closest(".topic-list-item");
    const originallyVisited = row.classList.contains("visited");
    row.classList.remove("visited");
    const unread = getComputedStyle(link).color;
    row.classList.add("visited");
    const read = getComputedStyle(link).color;
    row.classList.toggle("visited", originallyVisited);
    return [unread, read];
  });
  expect(readColor).toBe(unreadColor);
  const workshop = eventRows.getByRole("row").filter({ has: page.getByRole("link", { name: "Secondary Transactions Workshop", exact: true }) });
  const preview = community.locator(".svdex-event-description");
  const samples = [[communityLink, feedTitle]];
  if (isMobile) {
    await expect(eventRows.locator(".svdex-event-description")).toHaveCount(0);
  } else {
    await expect(preview).toContainText("Meet the SVDEX team");
    await expect(preview).toHaveCSS("white-space", "nowrap");
    await expect(preview).toHaveCSS("text-overflow", "ellipsis");
    samples.push([preview, feedPreview]);
  }
  for (const [element, reference] of samples) {
    const style = await typography(element);
    expect(style.size).toBeCloseTo(reference.size, 1);
    expect(style.lineHeight).toBeCloseTo(reference.lineHeight, 1);
    expect(style.weight).toBe(reference.weight);
    expect(style.color).toBe(reference.color);
  }
  await expect(community.locator(".discourse-tags:visible")).toHaveCount(0);
  await expect(community.locator(".svdex-event-going-count")).toHaveText(/^[1-9]\d*$/);
  await expect(workshop.getByRole("img", { name: "RSVP count unavailable" })).toBeVisible();
  await expect(eventRows.locator(".topic-last-activity:visible, .posts:visible, .svdex-offering-card__replies:visible")).toHaveCount(0);
  const relativeDates = eventRows.locator(".event-date-container");
  if (isMobile) {
    await expect(relativeDates).toHaveCount(0);
    const metadata = community.locator(".svdex-event-agenda-meta");
    const location = metadata.locator(".svdex-event-location");
    await expect(location).toContainText("Online");
    const [dateBox, locationBox] = await Promise.all([metadata.locator("time").boundingBox(), location.boundingBox()]);
    expect(locationBox.y).toBeCloseTo(dateBox.y, 0);
    expect(locationBox.x).toBeGreaterThanOrEqual(dateBox.x + dateBox.width);
  } else {
    await expect(relativeDates.first()).toHaveText(/.+/);
  }
  await expect(eventRows.locator("td:not(.main-link) .event-date-container, .topic-excerpt:not(.svdex-event-description):visible")).toHaveCount(0);
  await expect(eventRows.locator(".svdex-event-list-icon, .topic-poster, td.posters")).toHaveCount(0);
  const poster = community.locator(".svdex-event-poster a");
  await expect(poster).toHaveAttribute("href", /\/u\/svdex$/);
  const avatar = poster.locator("img.avatar");
  await expect(avatar).toBeVisible();
  const [avatarBox, titleBox, rowBox] = await Promise.all([avatar.boundingBox(), communityLink.boundingBox(), community.boundingBox()]);
  expect(avatarBox.x + avatarBox.width).toBeLessThan(titleBox.x);
  expect(avatarBox.y + avatarBox.height / 2).toBeCloseTo(rowBox.y + rowBox.height / 2, 0);
  await expect(eventRows.locator(".svdex-event-location").filter({ hasText: "Online" })).toBeVisible();
  if (!isMobile) {
    const locations = await eventRows.locator(".svdex-event-location").evaluateAll(elements => elements.map(element => {
      const cell = element.getBoundingClientRect();
      const row = element.closest(".topic-list-item").getBoundingClientRect();
      return Math.abs(cell.y + cell.height / 2 - row.y - row.height / 2);
    }));
    for (const offset of locations) expect(offset).toBeLessThan(2);
  }
  if (!isMobile) {
    for (const [label, selector] of [["Date", ".svdex-event-date"], ["Location", ".svdex-event-location"]]) {
      const [headingBox, cells] = await Promise.all([
        heading(label).boundingBox(),
        eventRows.locator(selector).evaluateAll(elements => elements.map(element => element.getBoundingClientRect().x)),
      ]);
      for (const x of cells) expect(x).toBeCloseTo(headingBox.x, 0);
    }
  }
  const [goingHeading, goingCell] = await Promise.all([
    heading("Going").boundingBox(),
    community.locator(".svdex-event-going").boundingBox(),
  ]);
  expect(goingHeading.x + goingHeading.width / 2).toBeCloseTo(goingCell.x + goingCell.width / 2, 0);
  if (isMobile) {
    const agenda = await community.locator(".svdex-event-agenda").boundingBox();
    expect(goingCell.y + goingCell.height / 2).toBeCloseTo(agenda.y + agenda.height / 2, 0);
  }
  await fitsScreen(page);
  await page.screenshot({ path: info.outputPath("event-list.png"), animations: "disabled" });
  await openCalendar.click();
  await expect(page).toHaveURL(/\/upcoming-events\/week\//);
  await expect(page.locator("#upcoming-events-calendar")).toBeVisible();
  await expect(page.getByRole("button", { name: "My events", exact: true })).toHaveCount(0);
  await expect(eventSidebar.getByRole("region", { name: "When" })).toHaveCount(0);
  const calendarInSidebar = !isMobile && await eventSidebar.isVisible();
  if (calendarInSidebar) {
    await expect(eventSidebar.locator(".tag-drop")).toHaveCount(0);
    await expect(search).toHaveCount(0);
    await expect(eventSidebar.getByRole("heading", { name: "View", exact: true })).toBeVisible();
    const calendarCreate = page.locator("#d-sidebar").getByRole("button", { name: "New Event", exact: true });
    await expect(calendarCreate).toBeVisible();
    const action = await calendarCreate.boundingBox();
    expect(action.y + action.height).toBeLessThan((await view.boundingBox()).y);
  } else {
    await expect(toolbar.locator(".svdex-mobile-list-label")).toHaveCount(0);
    await expect(toolbar.getByRole("button", { name: /^Filters/ })).toHaveCount(0);
    await expect(toolbar.getByRole("button", { name: "Search this page" })).toHaveCount(0);
    await expect(newEvent).toBeVisible();
    if (isMobile) {
      const [actions, date, previous, month] = await Promise.all([
        view.boundingBox(),
        page.locator(".fc-toolbar-title").boundingBox(),
        page.locator(".fc-prev-button").boundingBox(),
        page.locator(".fc-dayGridMonth-button").boundingBox(),
      ]);
      expect(actions.y + actions.height / 2).toBeCloseTo(date.y + date.height / 2, 0);
      expect(previous.y).toBeCloseTo(month.y, 0);
      await expect(page.getByRole("button", { name: "All events", exact: true })).toBeHidden();
    } else {
      expect((await view.boundingBox()).y).toBeLessThan((await page.locator("#upcoming-events-calendar").boundingBox()).y);
    }
  }
  await expect(openTopics).toBeVisible();
  if (isMobile) await expect(openCalendar).toHaveCount(0);
  else await expect(openCalendar).toHaveAttribute("aria-current", "page");
  await fitsScreen(page);
  await openTopics.click();
  await expect(page).toHaveURL(url => url.pathname === categoryPath("events"));
  await expect(openCalendar).toBeVisible();
  const eventTopicId = await community.getAttribute("data-topic-id");
  await community.locator(isMobile ? ".svdex-event-agenda-meta time" : ".svdex-event-location").click();
  await expect(page).toHaveURL(new RegExp(`/t/[^/]+/${eventTopicId}(?:[/?#]|$)`));
  await visit(page, `${categoryPath("events")}?tags=finance`);
  await expect(eventRows).toHaveCount(0);
  await expect(openCalendar).toBeVisible();
  if (inSidebar) {
    const sidebarToggle = page.locator(".d-header").getByTitle("Sidebar", { exact: true });
    for (const calendar of [false, true]) {
      if (calendar) await openCalendar.click();
      await sidebarToggle.click();
      await expect(eventSidebar).toHaveCount(0);
      await expect(view).toHaveCount(0);
      await expect(toolbar.getByRole("button", { name: "New Event", exact: true })).toHaveCount(0);
      await expect(toolbar.locator(".svdex-quick-events")).toBeHidden();
      await sidebarToggle.click();
      await expect(eventSidebar).toBeVisible();
      await expect(view).toBeVisible();
    }
  }
});

for (const [label, path, kind] of [
  ["Add person", () => "/people", "people"],
  ["Add company", () => "/companies?order=svdex_total_funding", "companies"],
  ["Add fund", () => "/companies?kind=funds&order=svdex_aum", "funds"],
]) {
  test(`guest ${label} opens a GitHub file draft`, async ({ page }) => {
    const editor = `https://github.com/ahe6/svdex/new/main/directory/${kind}`;
    await page.route(`${editor}?*`, route => route.fulfill({ body: "GitHub editor" }));
    await visit(page, path());
    await ready(page);
    await fitsScreen(page);
    await page.getByRole("button", { name: label, exact: true }).click();
    await page.waitForURL(`${editor}?*`);
    const draft = JSON.parse(new URL(page.url()).searchParams.get("value"));
    expect(draft.schema_version).toBe(1);
    expect(draft.sources).toEqual([{ url: "", note: "" }]);
  });
}

test("Restricted offering rows link to access requests and respect native category permissions", async ({ page, request }, info) => {
  await visit(page, "/all-forums");
  await ready(page);
  await expect(page.locator(".category-list").getByRole("link", { name: /Private offerings/i })).toHaveCount(0);

  const site = await (await request.get("/site.json")).json();
  expect(site).not.toHaveProperty("svdex_private_offerings_category_id");
  expect(site.categories.find(category => category.slug === "private-offerings")).toBeUndefined();

  await visit(page, categoryPath("offerings"));
  const selector = page.locator(".category-breadcrumb .category-drop .select-kit-header:visible").first();
  if (await selector.count()) {
    await selector.click();
    await expect(page.locator(".category-drop.is-expanded").getByText("Private offerings", { exact: true })).toHaveCount(0);
    await page.keyboard.press("Escape");
  }
  await expect(page.locator(".svdex-category-short, .svdex-tag-marker")).toHaveCount(0);
  await expect(page.locator(".svdex-private-access-notice")).toHaveCount(0);
  await proof(page, info, "private-offering-rows");
  await page.getByRole("link", { name: "Request access to this offering", exact: true }).first().click();
  await expect(page.getByRole("heading", { name: "Private deals", exact: true })).toBeVisible();
});

test("Private offerings browsing distinguishes ordinary and invited members", async ({ page }, info) => {
  test.skip(info.project.name !== "desktop", "The same native permissions apply to mobile.");
  const fixture = JSON.parse(localMemberScript(`
    ${nativeBrowserSession}
    password = SecureRandom.hex(24)
    members = %w[privbase privteam].map do |prefix|
      username = "#{prefix}_#{SecureRandom.hex(4)}"
      user = User.create!(username: username, email: "#{username}@example.invalid", password: password,
        active: true, approved: true, trust_level: 2)
      user.email_tokens.update_all(confirmed: true)
      user
    end
    Group.find_by!(name: SiteSetting.svdex_private_offerings_group_name).add(members.last)
    category = Category.find(SiteSetting.svdex_private_offerings_category_id)
    parent = Category.find(SiteSetting.svdex_listings_category_id)
    puts JSON.generate(ids: members.map(&:id), sessions: members.map { |user| browser_session(user, password) },
      url: category.url, category_id: category.id, offerings_url: parent.url)
  `).trim().split("\n").at(-1));
  const invited = await page.context().browser().newPage({ baseURL: "http://localhost:4080" });
  try {
    for (const [index, screen] of [page, invited].entries()) {
      await useLocalSession(screen, fixture.sessions[index]);
      await visit(screen, "/private-offerings");
      await expect(screen.locator("#private-submissions")).toHaveCount(0);
      const site = await (await screen.request.get("/site.json")).json();
      const link = screen.getByRole("link", { name: "View private deals", exact: true });
      if (index === 0) {
        expect(site).not.toHaveProperty("svdex_private_offerings_category_id");
        expect(site.categories.some(category => category.id === fixture.category_id)).toBe(false);
        await expect(link).toHaveCount(0);
        expect([403, 404]).toContain((await screen.request.get(fixture.url + ".json")).status());
      } else {
        expect(site.svdex_private_offerings_category_id).toBe(fixture.category_id);
        expect(site.categories.some(category => category.id === fixture.category_id)).toBe(true);
        await expect(link).toHaveAttribute("href", fixture.offerings_url + "?svdex_exemption=506b");
        await link.click();
        await expect(screen).toHaveURL(url => url.pathname === fixture.offerings_url && url.searchParams.get("svdex_exemption") === "506b");
        await expect(screen.locator(".svdex-private-access-notice")).toHaveCount(0);
      }
    }
  } finally {
    await invited.close();
    localMemberScript(`
      User.where(id: ${JSON.stringify(fixture.ids)}).find_each do |member|
        UserDestroyer.new(Discourse.system_user).destroy(member, { delete_posts: true, context: "Local private category check" })
      end
    `);
  }
});

test("Companies launches on All companies, with primary Offerings and saved interest links", async ({ page, isMobile }, info) => {
  await visit(page, "/");
  const tabs = page.getByRole("navigation", { name: "Companies views" });
  const companyTab = name => tabs.getByRole("link", { name, exact: true });
  const checkView = current => expect(companyTab(current)).toHaveAttribute("aria-current", "page");
  const banner = page.locator(".alert.svdex-private-access");
  await expect(banner).toHaveCount(0);
  const directoryTab = isMobile ? null : await companyTab("All").boundingBox();
  const mobileCompanyFilters = page.getByRole("dialog", { name: "Filters", exact: true });
  const openMobileCompanyFilters = () => page.locator(".svdex-company-screener-toolbar").getByRole("button", { name: /^Filters/ }).click();
  const selectMobileView = async (current, next) => {
    await page.getByRole("button", { name: `Companies views: ${current}`, exact: true }).click();
    await page.getByRole("list", { name: "Companies views" }).getByRole("link", { name: next, exact: true }).click();
  };
  if (isMobile) {
    await expect(tabs).toHaveCount(0);
    await expect(page.getByRole("button", { name: "Companies views: All Companies", exact: true })).toBeVisible();
    await expect(page.getByRole("button", { name: "Post buy interest", exact: true })).toHaveCount(0);
    const logo = page.locator(".d-header #site-logo");
    await expect(logo).toBeVisible();
    const [image, frame] = await Promise.all([logo.boundingBox(), page.locator(".d-header .title").boundingBox()]);
    expect(image.y).toBeGreaterThanOrEqual(frame.y - 0.5);
    expect(image.y + image.height).toBeLessThanOrEqual(frame.y + frame.height + 0.5);
  } else {
    await expect(tabs.getByRole("link")).toHaveText(["All", "Offerings"]);
    const tabRows = await tabs.getByRole("link").evaluateAll(links => links.map(link => {
      const { top, height } = link.getBoundingClientRect();
      return top + height / 2;
    }));
    expect(new Set(tabRows).size).toBe(1);
    await checkView("All");
  }
  const board = page.getByRole("table", { name: "Companies", exact: true });
  await expect(board.locator(".svdex-company-summary").first()).toBeVisible();
  await expect(board.getByRole("columnheader")).toHaveText(isMobile
    ? ["Company", "Valuation", "Sector", "Key People", "Buy interest", "Sell interest", "Activity"]
    : ["Company", "Last valuation", "Sector", "Key People", "Buy interest", "Sell interest", "Activity"]);
  await expect(board.getByRole("link", { name: "Keelwind Robotics", exact: true })).toBeVisible();
  if (!isMobile) {
    const valuation = board.getByRole("columnheader", { name: "Last valuation" });
    await valuation.getByRole("button", { name: "Last valuation" }).click();
    await expect(valuation).toHaveAttribute("aria-sort", "descending");
    const sidebar = page.locator("#d-sidebar");
    const add = await sidebar.getByRole("button", { name: "Add company", exact: true }).boundingBox();
    const search = await sidebar.getByRole("region", { name: "Search", exact: true }).boundingBox();
    const buyButton = sidebar.getByRole("button", { name: "Post buy interest", exact: true });
    const sellButton = sidebar.getByRole("button", { name: "Post sell interest", exact: true });
    await expect(sidebar.getByRole("heading", { name: "Indicate interest", exact: true })).toBeVisible();
    await expect(buyButton).toHaveText("Buy");
    await expect(sellButton).toHaveText("Sell");
    const [bid, ask] = await Promise.all([buyButton.boundingBox(), sellButton.boundingBox()]);
    expect(search.y).toBeGreaterThan(add.y + add.height);
    expect(bid.y).toBeGreaterThan(search.y + search.height);
    expect(ask.y).toBeCloseTo(bid.y, 0);
    expect(ask.x).toBeCloseTo(bid.x + bid.width, 0);
  }
  const noMarket = board.getByRole("row").filter({ has: page.getByRole("link", { name: "Breakwater Industrial Fund I", exact: true }) });
  await expect(noMarket.locator(".svdex-directory-fact--buy_interest .directory-table__value--user-field")).toHaveText("—");
  await expect(noMarket.getByRole("button", { name: /^(Bid|Ask)\b/ })).toHaveCount(0);
  if (!isMobile) {
    const sort = page.getByRole("region", { name: "Sort by", exact: true });
    await sort.locator(".select-kit-header").click();
    await page.getByRole("menuitemradio", { name: "Activity: newest first", exact: true }).click();
    await expect(page).toHaveURL(url => url.searchParams.get("order") === "svdex_market_activity");
  }
  await fitsScreen(page);

  const primary = page.getByRole("link", { name: "SVDEX — Series A Preferred", exact: true });
  const resale = page.getByRole("link", { name: "SVDEX — Ordinary Shares", exact: true });
  if (isMobile) {
    await openMobileCompanyFilters();
    await expect(mobileCompanyFilters.locator("h3").nth(0)).toHaveText("Stage");
    await expect(mobileCompanyFilters.locator("h3").nth(1)).toHaveText("Sector");
    await mobileCompanyFilters.getByRole("button", { name: "Done", exact: true }).click();
    await selectMobileView("All Companies", "Offerings");
    await expect(tabs).toHaveCount(0);
  } else {
    await companyTab("Offerings").click();
    await checkView("Offerings");
    const firstOfferingTab = await companyTab("All").boundingBox();
    expect(firstOfferingTab.x).toBeCloseTo(directoryTab.x, 0);
    expect(firstOfferingTab.y).toBeCloseTo(directoryTab.y, 0);
    await expect(companyTab("All")).toHaveAttribute("href", "/companies");
  }
  await expect(primary).toBeVisible();
  const offeringsTable = page.locator(".svdex-offerings-table");
  if (page.viewportSize().width > 640 || isMobile) {
    await expect(offeringsTable.getByRole("columnheader", { name: "Target", exact: true })).toBeVisible();
    await expect(offeringsTable.getByRole("columnheader", { name: "Minimum", exact: true })).toBeVisible();
  }
  const primaryRow = page.getByRole("row").filter({ has: primary });
  await expect(primaryRow.getByText("506(c)", { exact: true }).filter({ visible: true })).toBeVisible();
  const preview = primaryRow.locator(".svdex-security-preview");
  await expect(preview).toHaveText(/Preferred equity supporting/);
  await expect(preview).toHaveCSS("-webkit-line-clamp", "2");
  await expect(primaryRow.getByText("Equity", { exact: true }).filter({ visible: true })).toBeVisible();
  await expect(primaryRow.getByText(/\$20M valuation/)).toBeVisible();
  await expect(resale).toHaveCount(0);
  if (isMobile) {
    await expect(page.getByRole("button", { name: "Companies views: Offerings", exact: true })).toBeVisible();
    const scroller = page.locator(".svdex-offerings-scroll");
    await expect(scroller).toHaveCSS("scrollbar-width", "none");
    expect(await scroller.evaluate(element => element.scrollWidth > element.clientWidth)).toBe(true);
    await expect(primaryRow.getByRole("cell", { name: "506(c)", exact: true })).toBeVisible();
    await expect(primaryRow.getByRole("cell", { name: "$5M", exact: true })).toBeVisible();
    await expect(primaryRow.getByRole("cell", { name: "Equity", exact: true })).toBeVisible();
    await scroller.evaluate(element => { element.scrollLeft = element.scrollWidth; });
    await expect(offeringsTable.getByRole("columnheader", { name: "Exemption", exact: true })).toBeInViewport({ ratio: .99 });
    await fitsScreen(page);
  }

  await expect(page.locator(".svdex-private-access-notice")).toHaveCount(0);
  await expect(page.getByRole("link", { name: /SVDEX — Seed Preferred/ })).toHaveCount(0);
  await primary.click();
  await expect(page).toHaveURL(/\/securities\/interest\/offering-\d+$/);
  await expect(page.getByRole("heading", { name: "SVDEX — Series A Preferred", exact: true })).toBeVisible();
  const companyInformation = page.locator(".svdex-offering-overview .svdex-profile-description");
  const publicBuyInterest = page.getByRole("region", { name: "Public bids", exact: true });
  await expect(companyInformation).toBeVisible();
  await expect(page.getByText("Post-money", { exact: true })).toBeVisible();
  const recentUpdates = page.locator(".svdex-offering-overview .svdex-company-profile-updates");
  await expect(recentUpdates.getByRole("heading", { name: "Updates", exact: true })).toBeVisible();
  await expect(recentUpdates.getByRole("link", { name: "SVDEX: company research and offering discovery, together", exact: true })).toBeVisible();
  await expect(recentUpdates.getByRole("link", { name: "View all updates" })).toBeVisible();
  await expect(publicBuyInterest.getByRole("button", { name: "Post bid", exact: true })).toBeVisible();
  await expect(publicBuyInterest.getByText("Excludes private bids.")).toHaveCount(0);
  expect((await publicBuyInterest.boundingBox()).y).toBeGreaterThan((await companyInformation.boundingBox()).y);
  await expect(page.getByRole("region", { name: "Selling interest", exact: true })).toHaveCount(0);
  await expect(page.getByText("Offering details", { exact: true })).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Post an ask", exact: true })).toHaveCount(0);
  await expect(page.getByRole("link", { name: "Reply", exact: true })).toHaveCount(0);
  await fitsScreen(page);
  await page.screenshot({ path: info.outputPath("offering-detail.png"), animations: "disabled" });
  await expect(page.getByRole("link", { name: "Back to Offerings", exact: true })).toHaveCount(0);
  if (isMobile || !await page.locator("#d-sidebar").isVisible()) await page.goBack();
  else {
    const sidebar = page.locator("#d-sidebar");
    await sidebar.getByRole("link", { name: "Updates", exact: true }).click();
    const updates = page.getByRole("region", { name: "Updates", exact: true });
    await expect(updates.getByRole("columnheader", { name: "Post", exact: true })).toBeVisible();
    await expect(updates.getByRole("columnheader", { name: "Activity", exact: true })).toHaveText("Activity", { useInnerText: true });
    await expect(updates.locator(".svdex-updates-activity-header > .sr-only")).toHaveCount(0);
    await sidebar.getByRole("link", { name: "Back to offerings", exact: true }).click();
  }
  const restricted = offeringsTable.getByRole("row").filter({ hasText: "$24M cap" });
  await expect(restricted.getByRole("rowheader")).not.toContainText("Reticle Materials");
  await expect(restricted).toContainText("$3.5M");
  await expect(restricted).toContainText("$25K");
  await restricted.getByRole("link", { name: "Request access to this offering" }).click();
  await expect(page).toHaveURL(/\/private-offerings$/);
  await fitsScreen(page);

  await visit(page, `${categoryPath("interest")}?svdex_interest_side=sell`);
  await expect(page.getByRole("link", { name: "Keelwind common shares available from an early holder", exact: true })).toBeVisible();
  await expect(primary).toHaveCount(0);
  await expect(page.getByRole("navigation", { name: "Companies views" })).toHaveCount(0);
  await expect(page.locator(".navigation-container .category-breadcrumb")).toBeHidden();
  await fitsScreen(page);
  await visit(page, "/company-directory");
  if (!isMobile) {
    await page.getByRole("button", { name: "Post buy interest", exact: true }).click();
    await expect(page).toHaveURL(/\/login$/);
  }

  await visit(page, categoryPath("offerings"));
  const filterStage = async name => {
    if (isMobile) await openMobileCompanyFilters();
    const container = isMobile ? mobileCompanyFilters : page.locator("#d-sidebar");
    const selector = container.getByRole("region", { name: "Stage", exact: true }).locator("summary");
    await selector.click();
    await page.getByRole("menuitemradio", { name, exact: true }).click();
    if (isMobile) await mobileCompanyFilters.getByRole("button", { name: "Done", exact: true }).click();
  };
  if (isMobile) {
    await selectMobileView("Offerings", "All Companies");
  } else {
    await companyTab("All").click();
  }
  await filterStage("Series A");
  await expect(page).toHaveURL(url => url.pathname === "/companies" && url.searchParams.get("svdex_stage") === "Series A");
  await expect(board.getByRole("link", { name: "Keelwind Robotics", exact: true })).toBeVisible();
  await expect(board.getByRole("link", { name: "Harborlight Energy", exact: true })).toHaveCount(0);
  await filterStage("Upper middle market");
  await expect(page.getByText("No companies match these filters.", { exact: true })).toBeVisible();
  await fitsScreen(page);
});

test("Latest shows excerpts with time and replies at the right", async ({ page, isMobile }, info) => {
  await visit(page, "/updates");
  const atFeed = (url, mode) => url.pathname === `/${mode}` && url.searchParams.get("svdex_topics") === "1";
  await expect(page).toHaveURL(url => atFeed(url, "latest"));
  await expect(page).toHaveTitle(/Updates/);
  const list = page.locator(".topic-list.svdex-updates-list");
  if (!isMobile) await expect(list.getByRole("columnheader", { name: "Post", exact: true })).toBeVisible();
  const row = list.locator(".topic-list-item").filter({ hasText: "Relayframe Systems rolls out offline maintenance reporting" });
  await expect(row.locator(".topic-excerpt")).toContainText("Relayframe Systems");
  await expect(list.locator(".topic-list-item:not(.pinned) .topic-excerpt").first()).toBeVisible();
  await expect(list.locator(".list-vote-count").first()).toBeHidden();
  await expect(list.locator(".topic-list-item .discourse-tags:visible")).toHaveCount(0);
  await expect(list.locator(".topic-list-item .badge-category__name:visible")).toHaveCount(0);
  await expect(page.locator(".list-controls .navigation-container > .category-breadcrumb")).toBeHidden();
  await expect(row.getByRole("button", { name: /upvote/i })).toHaveCount(0);
  const [timeBox, repliesBox] = await Promise.all([
    row.locator(".svdex-updates-activity-time").boundingBox(),
    row.locator(".svdex-updates-activity-replies").boundingBox(),
  ]);
  expect(timeBox.x + timeBox.width).toBeCloseTo(repliesBox.x + repliesBox.width, 0);
  expect(timeBox.y + timeBox.height).toBeLessThanOrEqual(repliesBox.y);
  await expect(page.locator(".custom-topic-layout, .custom-right-sidebar")).toHaveCount(0);

  if (isMobile) {
    await expect(list.locator(".topic-list-item.pinned .topic-excerpt:visible")).toHaveCount(0);
    await expect(row.locator(".topic-excerpt")).toHaveCSS("-webkit-line-clamp", "3");
    const rail = row.locator(".svdex-updates-mobile-activity");
    const [rowBox, railBox, titleBox] = await Promise.all([row.boundingBox(), rail.boundingBox(), row.locator(".main-link").boundingBox()]);
    expect(railBox.x).toBeGreaterThan(rowBox.x + rowBox.width * 0.7);
    expect(railBox.x + railBox.width).toBeLessThanOrEqual(rowBox.x + rowBox.width);
    expect(railBox.y).toBeCloseTo(titleBox.y, 0);
    await expect(rail.locator("a")).toHaveCount(2);
  } else {
    await expect(list.getByRole("columnheader", { name: "Views", exact: true })).toHaveCount(0);
    const header = list.locator(".svdex-updates-activity-header");
    await expect(header).toContainText("Activity");
    await expect(list.getByRole("columnheader", { name: /^(Replies|Upvotes)$/ })).toHaveCount(0);
    await expect(row.locator(".svdex-updates-activity-cell a")).toHaveCount(2);
    await expect(row.locator("td.posters .avatar").first()).toBeVisible();
  }
  await fitsScreen(page);
  const { width, height } = page.viewportSize();
  await page.screenshot({ path: info.outputPath("updates.png"), animations: "disabled", clip: { x: 0, y: 0, width, height } });

  const menu = page.getByRole("button", { name: "Navigation menu", exact: true });
  if (isMobile) await menu.click();
  else if (await page.locator("#d-sidebar").isHidden()) {
    await page.locator(".d-header").getByTitle("Sidebar", { exact: true }).click();
  }
  const sidebar = page.locator(isMobile ? ".sidebar-hamburger-dropdown" : "#d-sidebar");
  const filters = sidebar.getByRole("region", { name: "Latest filters" });
  await expect(sidebar.getByRole("button", { name: "More", exact: true })).toHaveCount(0);
  if (isMobile) {
    await expect(filters).toHaveCount(0);
    await visit(page, "/updates");
  } else {
    const tags = filters.getByRole("region", { name: "Tags", exact: true });
    await tags.locator(".select-kit-header").click();
    await tags.getByRole("searchbox").fill("buy-interest");
    await tags.getByRole("menuitemradio", { name: /^buy-interest/ }).click();
    await expect(page).toHaveURL(url => atFeed(url, "latest") && url.searchParams.get("tags") === "buy-interest");
    await expect(list.getByRole("link", { name: /Interested in \$250K of Keelwind/ })).toBeVisible();
    await expect(row).toHaveCount(0);
    await visit(page, "/updates");
    const search = sidebar.getByRole("textbox", { name: "Search posts" });
    await search.fill("offline");
    await search.press("Enter");
    await expect(page).toHaveURL(url => atFeed(url, "latest") && url.searchParams.get("search") === "offline");
    await expect(row).toBeVisible();
    await expect(list.getByRole("link", { name: "Reticle Materials — Seed SAFE", exact: true })).toHaveCount(0);
    await visit(page, "/updates");
  }

  const tabs = page.locator("#navigation-bar");
  const views = isMobile ? page.locator(".list-control-toggle-link-content:visible") : tabs;
  const newPost = page.getByRole("button", { name: "New post", exact: true });
  await expect(newPost).toHaveCount(0);
  if (isMobile) await tabs.getByRole("button", { name: "Latest", exact: true }).click();
  await expect(views.getByRole("link")).toHaveText(["Latest"]);
  await expect(views.getByRole("link", { name: "Latest", exact: true })).toHaveAttribute("aria-current", "page");
  if (isMobile) await page.keyboard.press("Escape");
  await expect(page.getByRole("button", { name: /^Filters/ })).toHaveCount(0);
  const response = await page.request.get("/latest.json?svdex_topics=1");
  expect(response.ok()).toBeTruthy();
  const publications = (await response.json()).topic_list.topics.map(topic => topic.created_at);
  expect(publications).toEqual([...publications].sort().reverse());
  const following = await page.request.get("/latest.json?svdex_topics=following");
  expect((await following.json()).topic_list.topics).toEqual([]);
  await row.locator("a.raw-topic-link").click();
  await expect(page).toHaveURL(/\/t\//);
  await expect(page.locator(".topic-category .badge-category__wrapper").first()).toBeHidden();
  await expect(page.locator(".topic-header-extra .list-tags:visible, .more-topics__container .discourse-tags:visible")).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Vote", exact: true })).toBeVisible();

  await visit(page, "/latest");
  await expect(page).toHaveTitle(/Updates/);
  await expect(list).toBeVisible();
});

test("Securities applies and clears each listing filter immediately", async ({ page, isMobile }, info) => {
  await visit(page, categoryPath("offerings"));
  await ready(page);
  const toolbar = page.locator(".navigation-container");
  const quick = toolbar.locator(".svdex-quick-filters");
  const sidebar = page.getByRole("region", { name: "Listing filters" });
  const inSidebar = !isMobile && await page.locator("#d-sidebar").isVisible();
  const panel = inSidebar ? sidebar : page.getByRole("dialog", { name: "Listing filters" });
  const filter = quick.getByRole("button", { name: /^Filters/ });
  if (inSidebar) {
    await expect(quick).toBeHidden();
  } else {
    await expect(sidebar).toHaveCount(0);
    await expect(filter).toBeVisible();
  }
  await expect(toolbar.locator(".svdex-catalog-heading, #navigation-bar")).toBeHidden();
  await expect(page.locator(".svdex-offerings-table tbody")).toBeVisible();
  const add = page.getByRole("button", { name: "Add security", exact: true });
  await expect(add).toBeVisible();
  if (inSidebar) {
    await expect(page.locator("#d-sidebar").getByRole("button", { name: "Add security", exact: true })).toBeVisible();
    await expect(sidebar.getByRole("button", { name: "Add security", exact: true })).toHaveCount(0);
    await expect(sidebar.getByRole("search", { name: "Search listings" })).toBeVisible();
  }
  if (isMobile) {
    await expectCenteredFilterIcon(filter);
    const search = await toolbar.getByRole("button", { name: "Search this page", exact: true }).boundingBox();
    const filterBox = await filter.boundingBox();
    expect(search.x + search.width).toBeLessThanOrEqual(filterBox.x);
  }
  const dealsHeadings = page.locator(".svdex-offerings-table thead");
  await expect(dealsHeadings.getByRole("columnheader", { name: "Offering" })).toBeVisible();
  if (inSidebar) {
    const viewBar = await page.locator(".svdex-deal-view-bar").boundingBox();
    const headings = await dealsHeadings.boundingBox();
    expect(headings.y).toBeGreaterThanOrEqual(viewBar.y + viewBar.height);
    expect(headings.y - viewBar.y - viewBar.height).toBeLessThanOrEqual(16);
  }
  await expect(dealsHeadings.getByRole("columnheader", { name: "Terms" })).toBeVisible();
  const topics = page.locator(".svdex-offerings-table tbody").getByRole("row");
  const applied = page.getByRole("region", { name: "Applied listing filters" });
  if (!inSidebar) await filter.click();
  await expect(panel.locator(".svdex-filter-group h3:visible")).toHaveText([
    ...(inSidebar ? ["Search"] : []), ...(isMobile ? ["View"] : []), "Sort by", "Post-money valuation (USD)", "Security type", "Exemption", "Sector", "Tags",
  ]);
  await expect(panel.getByRole("button", { name: /^(Apply|Reset)$/ })).toHaveCount(0);
  const highest = panel.getByRole("button", { name: "Highest valuation", exact: true });
  const lowest = panel.getByRole("button", { name: "Lowest valuation", exact: true });
  await lowest.click();
  await expect(page).toHaveURL(url => url.searchParams.get("order") === "svdex_offering_valuation" && url.searchParams.get("ascending") === "true");
  await expect(lowest).toHaveAttribute("aria-pressed", "true");
  await highest.click();
  await expect(highest).toHaveAttribute("aria-pressed", "true");
  await panel.getByRole("button", { name: "Newest listings", exact: true }).click();
  await expect(page).toHaveURL(url => url.searchParams.get("order") === "created");
  const newestURL = page.url();
  const equity = panel.getByRole("button", { name: "Equity", exact: true });
  const sector = panel.getByRole("region", { name: "Sector", exact: true });
  const valuation = panel.getByRole("button", { name: "$10M to under $50M", exact: true });
  await equity.click();
  await expect(page).toHaveURL(url => url.searchParams.get("svdex_security") === "equity");
  await expect(equity).toHaveAttribute("aria-pressed", "true");
  await sector.locator("summary").click();
  await sector.getByRole("menuitemradio", { name: "Finance", exact: true }).click();
  await expect(page).toHaveURL(url => url.searchParams.get("tags") === "finance");
  await valuation.click();
  await expect(page).toHaveURL(url => url.searchParams.get("svdex_valuation") === "10m-50m");
  await expect(applied.locator("li")).toHaveText(["Equity", "$10M to under $50M", "finance"]);
  await expect(topics).toHaveCount(1);
  await expect(topics.getByRole("link", { name: "SVDEX — Series A Preferred", exact: true })).toBeVisible();

  const exemption = panel.getByRole("button", { name: "506(c)", exact: true });
  await exemption.click();
  await expect(page).toHaveURL(url => url.searchParams.get("svdex_exemption") === "506c");
  await expect(applied.locator("li")).toHaveText(["Equity", "$10M to under $50M", "506(c)", "finance"]);
  await exemption.click();
  await expect(page).toHaveURL(url => !url.searchParams.has("svdex_exemption"));
  await equity.click();
  await expect(page).toHaveURL(url => !url.searchParams.has("svdex_security") && url.searchParams.has("tags"));
  await sector.getByRole("button", { name: "Clear input", exact: true }).click();
  await expect(page).toHaveURL(url => !url.searchParams.has("tags"));
  await valuation.click();
  await expect(page).toHaveURL(newestURL);
  await expect(applied).toHaveCount(0);
  if (!inSidebar) await page.keyboard.press("Escape");
  if (inSidebar) {
    const sidebarToggle = page.locator(".d-header").getByTitle("Sidebar", { exact: true });
    await sidebarToggle.click();
    await expect(filter).toBeHidden();
    await expect(add).toHaveCount(0);
    await expect(toolbar.locator(".svdex-offering-toolbar-search")).toBeHidden();
    await expect(page.getByRole("navigation", { name: "Companies views" })).toBeVisible();
    await sidebarToggle.click();
    await expect(sidebar).toBeVisible();
  } else {
    await expect(filter).toBeVisible();
  }
  await fitsScreen(page);
  await proof(page, info, "offerings-feed");
  await add.click();
  await expect(page).toHaveURL(/\/login$/);
});

test("Retired page aliases are gone and direct Categories browsing works", async ({ page, request }) => {
  for (const path of ["/discussion-forums", "/news", "/news-feed.json", "/topics", "/securities"]) {
    const response = await request.get(path, { maxRedirects: 0 });
    expect(response.status(), path).toBe(404);
  }
  await visit(page, "/latest");
  await expect(page).toHaveURL(/\/latest$/);
  await expect(page).toHaveTitle(/Updates/);
  await visit(page, "/all-forums");
  const discussion = page.locator(".category-list").getByRole("link", { name: "Discussion", exact: true });
  await discussion.click();
  await expect(page).toHaveURL(url => url.pathname === categoryPath("discussion"));
  await expect(page.locator("#navigation-bar .svdex-forum-chat, .svdex-forum-sections")).toHaveCount(0);
  await fitsScreen(page);
});

test("ordinary topic feeds share the compact layout without column labels or terms", async ({ page }) => {
  for (const path of [categoryPath("discussion"), categoryPath("interest")]) {
    await visit(page, path);
    const list = page.locator(".topic-list.svdex-compact-topics");
    await expect(list).toBeVisible();
    await expect(list.locator(".topic-list-header")).toBeHidden();
    await expect(list.locator(".topic-excerpt").first()).toBeVisible();
    await expect(list.locator(".svdex-offering-terms, .svdex-offering-card__preview")).toHaveCount(0);
    await fitsScreen(page);
  }
});

test("Discussion keeps topical tags and hides its repeated category label", async ({ page }) => {
  await visit(page, categoryPath("discussion"));
  const talk = page.locator(".svdex-discussion-topics");
  await expect(talk.getByRole("link", { name: /^What do you check before reading an offering/ })).toBeVisible();
  await expect(talk.locator(".topic-list-item.category-discussion .badge-category__wrapper:visible")).toHaveCount(0);
  await expect(talk.getByRole("link", { name: "finance", exact: true }).first()).toBeVisible();
});

test("primary navigation follows the same order in the header, sidebar and menu", async ({ page, isMobile }) => {
  const errors = [];
  page.on("pageerror", error => errors.push(error.message));
  await visit(page, "/latest");
  await ready(page);
  await expect(page).toHaveTitle(/Updates/);
  await expect(page.locator(".svdex-updates-list")).toBeVisible();
  await expect(page.locator("body")).not.toHaveClass(/svdex-bulletin/);
  const accessNotice = page.locator(".svdex-private-access-notice");
  await expect(accessNotice).toHaveCount(0);
  const header = page.getByRole("navigation", { name: "Primary navigation" });
  const menu = page.getByRole("button", { name: "Navigation menu", exact: true });
  const sidebar = page.locator(isMobile ? ".sidebar-hamburger-dropdown" : "#d-sidebar");
  const wide = page.viewportSize().width >= 1056;
  const nav = wide ? header : sidebar;
  const primaryNames = /^(Securities|Events|Updates|Companies|People|Funds|Programs)$/;
  const primaryOrder = ["Companies", "Funds", "People", "Programs", "Events", "Updates"];
  if (wide) {
    await expect(page.locator("body")).not.toHaveClass(/sidebar-animate/);
    const logo = await page.locator(".d-header .title").boundingBox();
    const navBox = await header.boundingBox();
    const panel = await page.locator(".d-header .panel").boundingBox();
    expect(navBox.x).toBeGreaterThanOrEqual(logo.x + logo.width);
    expect(navBox.x + navBox.width).toBeLessThanOrEqual(panel.x);
    const logoGap = navBox.x - logo.x - logo.width;
    const panelGap = panel.x - navBox.x - navBox.width;
    expect(Math.abs(logoGap - panelGap)).toBeLessThan(2);
    expect(Math.abs(navBox.y + navBox.height / 2 - logo.y - logo.height / 2)).toBeLessThan(2);
    const dealsLink = nav.getByRole("link", { name: "Companies", exact: true });
    await dealsLink.hover();
    await expect(dealsLink).toHaveCSS("text-decoration-line", "none");
    expect(await dealsLink.evaluate(link => getComputedStyle(link, "::after").content)).toBe("none");
    await expect(sidebar.getByRole("link", { name: primaryNames })).toHaveCount(0);
  } else {
    await expect(header).toBeHidden();
    if (isMobile) await menu.click();
  }
  await expect(sidebar.getByRole("link", { name: "Messages", exact: true })).toHaveCount(0);
  await expect(nav.getByRole("link", { name: primaryNames })).toHaveText(primaryOrder);
  const retiredLinks = /^(Home|Bulletin|Offerings|Buy\/Sell|Secondaries|Forums|Interest|Products|Pre-sales|My Listings)$/;
  await expect(nav.getByRole("link", { name: retiredLinks })).toHaveCount(0);
  await expect(sidebar.getByRole("link", { name: retiredLinks })).toHaveCount(0);
  const destinations = [
    ["Companies", "/companies"],
    ["Funds", "/fund-directory"],
    ["Events", categoryPath("events")],
    ["People", "/person-directory"],
    ["Programs", "/programs"],
    ["Updates", "/latest?svdex_topics=1"],
  ];
  const directoryPickers = {
    Companies: ["Open offerings", "Sort by", "Last valuation", "Entity type", "Sector", "Stage"],
    People: ["Sort by", "Role", "Age", "Location", "All-Time Money"],
  };
  const sidebarActions = {
    Events: ["New Event", "Search events"],
    Companies: ["Add company", "Search companies"],
    People: ["Add person", "Search by name"],
  };
  for (const [name, path] of destinations) {
    const link = nav.getByRole("link", { name, exact: true });
    await link.click();
    await expect(page).toHaveURL(url => (path.includes("?") ? url.pathname + url.search : url.pathname) === path);
    await expect(page).toHaveTitle(new RegExp(name, "i"));
    if (wide) await expect(link).toHaveAttribute("aria-current", "page");
    const activityFeed = name === "Updates";
    if (name === "Events") {
      const controls = isMobile ? page.getByRole("navigation", { name: "Event view" })
        : page.getByRole("region", { name: "Event filters" });
      await expect(controls).toBeVisible();
      if (!isMobile) {
        const heading = page.locator(".svdex-events-topics .topic-list-header");
        await expect(heading).toBeVisible();
        const [eventHeader, eventTabs] = await Promise.all([heading.boundingBox(), page.locator("#navigation-bar").boundingBox()]);
        expect(eventHeader.y).toBeGreaterThanOrEqual(eventTabs.y + eventTabs.height);
      }
    } else if (activityFeed) {
      await expect(page.locator("#topic-list-heading")).toHaveText("All latest topics");
    } else {
      await expect(page.getByRole("heading", { name, exact: true })).toBeAttached();
    }
    await expect(accessNotice).toHaveCount(0);
    if (directoryPickers[name]) {
      const quick = page.locator(".svdex-directory-filter-sidebar:visible, .svdex-filter-bar__actions:visible");
      if (isMobile) {
        await expect(quick.locator(".svdex-quick-filter")).toHaveCount(0);
        await quick.getByRole("button", { name: "Filters", exact: true }).click();
      } else {
        await expect(quick.getByRole("button", { name: "Filters", exact: true })).toHaveCount(0);
      }
      const filters = isMobile ? page.getByRole("dialog", { name: "Filters" }) : quick;
      for (const filter of directoryPickers[name]) {
        await expect(filters.getByRole("heading", { name: filter, exact: true })).toBeVisible();
      }
      const firstHeadings = name === "Companies"
        ? (isMobile ? ["Stage", "Sector", "Open offerings"] : ["Sector", "Open offerings", "Sort by"])
        : directoryPickers.People;
      const headings = filters.locator(".svdex-filter-groups h3:visible");
      for (const [index, heading] of firstHeadings.entries()) await expect(headings.nth(index)).toHaveText(heading);
      if (name === "People") {
        if (!isMobile) {
          const heading = page.locator(".svdex-people-table .directory-table__header");
          await expect(heading).toBeVisible();
        }
        await expect(filters.getByRole("heading", { name: "Affiliation", exact: true })).toHaveCount(0);
        await filters.getByRole("button", { name: "Under 30", exact: true }).click();
        await expect(page).toHaveURL(url => url.searchParams.get("svdex_age_range") === "under_30");
        await filters.getByRole("region", { name: "All-Time Money", exact: true }).getByRole("button", { name: "Undisclosed", exact: true }).click();
        await expect(page).toHaveURL(url => url.searchParams.get("svdex_age_range") === "under_30" && url.searchParams.get("svdex_money_range") === "undisclosed");
      }
      if (isMobile) await filters.getByRole("button", { name: "Done" }).click();
    }
    if (!isMobile && await sidebar.isVisible() && sidebarActions[name]) {
      await expect(page.locator("body")).not.toHaveClass(/sidebar-animate/);
      const [action, search] = sidebarActions[name];
      const create = sidebar.getByRole("button", { name: action, exact: true });
      await expect(create).toBeVisible();
      const searchArea = sidebar.locator(".svdex-sidebar-search");
      await expect.poll(async () => {
        const [actionBox, filterBox] = await Promise.all([create.boundingBox(), searchArea.boundingBox()]);
        return Math.abs(actionBox.width - filterBox.width);
      }).toBeLessThan(2);
      const createBox = await create.boundingBox();
      if (search) {
        const searchHeading = sidebar.getByRole("heading", { name: "Search", exact: true });
        await expect(searchHeading).toBeVisible();
        await expect(sidebar.locator(".svdex-sidebar-search")).toHaveCSS("border-block-start-width", "0px");
        const field = sidebar.getByRole("combobox", { name: search, exact: true })
          .or(sidebar.getByRole("textbox", { name: search, exact: true }))
          .or(sidebar.getByRole("searchbox", { name: search, exact: true }));
        await expect(field).toBeVisible();
        const searchBox = await field.boundingBox();
        const headingBox = await searchHeading.boundingBox();
        expect(createBox.y + createBox.height).toBeLessThan(headingBox.y);
        expect(headingBox.y + headingBox.height).toBeLessThan(searchBox.y);
      }
      if (name === "Companies") {
        await expect(sidebar.getByRole("button", { name: "Post interest", exact: true })).toHaveCount(0);
      }
      const sidebarToggle = page.locator(".d-header").getByTitle("Sidebar", { exact: true });
      await sidebarToggle.click();
      await expect(sidebar).toBeHidden();
      const toolbar = page.locator(".navigation-container, .directory-controls");
      await expect(toolbar.getByRole("button", { name: action, exact: true })).toHaveCount(0);
      await expect(toolbar.getByRole("button", { name: /^(Filters|Search this page)\b/ })).toHaveCount(0);
      if (search) await expect(toolbar.getByLabel(search, { exact: true }).filter({ visible: true })).toHaveCount(0);
      await sidebarToggle.click();
      await expect(create).toBeVisible();
    }
    await fitsScreen(page);
    if (isMobile) await menu.click();
    else await expect(link).toHaveClass(/active/);
    if (!activityFeed) {
      await expect(sidebar.getByRole("button", { name: "More", exact: true })).toHaveCount(0);
      await expect(sidebar.locator(".sidebar-footer-wrapper")).toBeHidden();
    }
    if (!wide) {
      const primarySidebar = activityFeed ? sidebar.locator('[data-section-name="community"]') : sidebar;
      await expect(primarySidebar.getByRole("link", { name: primaryNames })).toHaveText(primaryOrder);
    }
  }
  expect(errors).toEqual([]);
});

test("People previews past affiliations and opens the full list", async ({ page, isMobile }) => {
  await visit(page, "/person-directory");
  await ready(page);
  const people = page.getByRole("table", { name: "People", exact: true });
  const maya = people.getByRole("row").filter({ has: page.getByRole("heading", { name: "Maya Chen" }) });
  const history = maya.locator(".svdex-person-fact--history");
  await expect(history.locator(".svdex-reference-name")).toHaveText(["Northstar Instruments", "Harbor Financial Technology Research Group"]);
  await expect(history.getByRole("link", { name: "Northstar Instruments" })).toHaveAttribute("href", "/company/northstar-instruments");
  await expect(history.getByRole("link", { name: "Harbor Financial Technology Research Group" })).toHaveCount(0);
  const names = await people.getByRole("rowheader").getByRole("heading").allTextContents();
  expect(names.length).toBeGreaterThan(1);
  expect(names).toEqual(names.toSorted((a, b) => a.localeCompare(b)));
  const more = history.locator(".svdex-reference-line").nth(1).getByRole("button", { name: "Show more past affiliations for Maya Chen" });
  await expect(more).toHaveText("+2");
  await expect(more).toHaveCSS("font-size", await history.locator(".svdex-reference-name").first().evaluate(element => getComputedStyle(element).fontSize));
  await expect(history.getByText("Cedarline Systems", { exact: true })).toHaveCount(0);
  const oldHeight = (await maya.boundingBox()).height;
  if (isMobile) {
    await more.evaluate(element => element.scrollIntoView({ block: "nearest", inline: "end" }));
    await more.tap();
  } else {
    await more.hover();
  }
  const fullHistory = page.getByRole("list", { name: "Past affiliations", exact: true });
  await expect(fullHistory.getByRole("listitem")).toHaveText([
    "Northstar Instruments", "Harbor Financial Technology Research Group",
    "Cedarline Systems", "East Bay Engineering Collaborative",
  ]);
  await expect(fullHistory.getByRole("link", { name: "Northstar Instruments" })).toHaveAttribute("href", "/company/northstar-instruments");
  expect((await maya.boundingBox()).height).toBe(oldHeight);
  await page.keyboard.press("Escape");
  await expect(fullHistory).toBeHidden();
  if (page.viewportSize().width >= 1200) {
    const truncatedAffiliation = history.locator(".svdex-reference-name").nth(1);
    await truncatedAffiliation.hover();
    const tooltip = page.getByRole("tooltip", { name: "Harbor Financial Technology Research Group", exact: true });
    await expect(tooltip).toBeVisible({ timeout: 1200 });
    const personName = maya.getByRole("heading", { name: "Maya Chen" });
    await personName.hover();
    await expect(page.getByRole("tooltip")).toHaveCount(0);

    const personHeader = people.getByRole("columnheader", { name: "Person", exact: true });
    await expect(personHeader).toBeVisible();
    await expect(personHeader.getByRole("button")).toHaveCount(0);
    const headings = (await people.getByRole("columnheader").allTextContents()).map(heading => heading.trim());
    expect(headings).toEqual(["Person", "Current affiliations", "Current roles", "Past affiliations", "Location", "Age", "All-Time Money"]);
    await expect(people.getByRole("columnheader", { name: "Past affiliations", exact: true })).toHaveCSS("justify-content", "center");
    const [historyBox, firstAffiliation] = await Promise.all([
      history.boundingBox(),
      history.locator(".svdex-reference-name").first().boundingBox(),
    ]);
    expect(firstAffiliation.x + firstAffiliation.width / 2).toBeCloseTo(historyBox.x + historyBox.width / 2, 0);
    await expect(history.locator(".svdex-reference-line").nth(1)).toHaveCSS("justify-content", "center");
    for (const [column, value] of [["Current roles", "Partner"], ["Current affiliations", "SVDEX Opportunity Fund I"]]) {
      const heading = people.getByRole("columnheader", { name: column }).locator(".header-contents");
      const [labelBox, valueBox] = await Promise.all([heading.boundingBox(), maya.getByText(value, { exact: true }).boundingBox()]);
      expect(Math.abs(labelBox.x + labelBox.width / 2 - valueBox.x - valueBox.width / 2)).toBeLessThan(2);
    }
    await fitsScreen(page);
    await expect(people.getByRole("columnheader").getByRole("button")).toHaveCount(0);
    const roleFilter = page.locator("#d-sidebar").getByRole("region", { name: "Role", exact: true });
    const roleDropdown = roleFilter.locator(".select-kit-header");
    if (await roleDropdown.count()) {
      await roleDropdown.click();
      await page.getByRole("menuitemradio", { name: "Founder", exact: true }).click();
    } else {
      await roleFilter.getByRole("button", { name: "Founder", exact: true }).click();
    }
    await expect(page).toHaveURL(url => url.searchParams.get("svdex_role") === "Founder");
    await expect(people.getByRole("heading", { name: "Daniel Park" })).toBeVisible();
    await expect(people.getByRole("heading", { name: "Maya Chen" })).toHaveCount(0);
    await expect(people.getByRole("columnheader", { name: "Current affiliations", exact: true }).getByRole("button")).toHaveCount(0);
  }
});

test("Numeric directory sorts put the metric next to the name", async ({ page, isMobile }) => {
  for (const [name, path, metric, sortLabel, cellClass] of [
    ["Companies", "/companies", "Buy interest", "Buy interest: highest first", ".svdex-directory-fact--buy_interest"],
    ["Funds", "/fund-directory", "Buy interest", "Buy interest: highest first", ".svdex-directory-fact--buy_interest"],
    ["People", "/people", "All-Time Money", "All-Time Money: highest first", ".svdex-person-fact--money"],
  ]) {
    await visit(page, path);
    const table = page.getByRole("table", { name, exact: true });
    const headers = table.getByRole("columnheader");
    const firstFact = await headers.nth(1).textContent();
    const scroller = table.locator("..");
    if (isMobile) await scroller.evaluate(element => { element.scrollLeft = 160; });

    const changeSort = async label => {
      if (isMobile) await page.locator(".svdex-filter-bar").getByRole("button", { name: /^Filters/ }).click();
      const filters = isMobile ? page.getByRole("dialog", { name: "Filters", exact: true }) : page.locator("#d-sidebar");
      await filters.getByRole("region", { name: "Sort by", exact: true }).locator(".select-kit-header").click();
      await page.getByRole("menuitemradio", { name: label, exact: true }).click();
      if (isMobile) await filters.getByRole("button", { name: "Done", exact: true }).click();
    };

    await changeSort(sortLabel);
    const heading = headers.nth(1);
    await expect(heading).toHaveText(metric);
    await expect(heading).toHaveAttribute("aria-sort", "descending");
    const firstCell = table.getByRole("row").first().getByRole("cell").first();
    await expect(firstCell).toHaveClass(new RegExp(cellClass.slice(1)));
    const [headerBox, cellBox] = await Promise.all([heading.boundingBox(), firstCell.boundingBox()]);
    expect(cellBox.x).toBeCloseTo(headerBox.x, 0);
    expect(cellBox.width).toBeCloseTo(headerBox.width, 0);
    if (isMobile) {
      await expect.poll(() => scroller.evaluate(element => element.scrollLeft)).toBe(0);
      const bounds = await scroller.boundingBox();
      expect(headerBox.x + headerBox.width).toBeLessThanOrEqual(bounds.x + bounds.width + 1);
    }

    if (name === "People") {
      await changeSort("Age: youngest first");
      await expect(heading).toHaveText("Age");
      await expect(heading).toHaveAttribute("aria-sort", "ascending");
      await expect(heading).toBeInViewport();
    } else {
      await heading.getByRole("button", { name: metric, exact: true }).click();
      await expect(heading).toHaveAttribute("aria-sort", "ascending");
      await expect.poll(() => heading.getByRole("button").evaluate(button => getComputedStyle(button, "::after").borderTopStyle)).toBe("solid");
    }

    await changeSort("Name: A–Z");
    await expect(headers.nth(1)).toHaveText(firstFact);
    if (name === "People") await expect(table.locator("[aria-sort]")).toHaveCount(0);
    else await expect(headers.first()).toHaveAttribute("aria-sort", "ascending");
  }
});

test("Directory bios share the same width and keep later columns in the scroll area", async ({ page }) => {
  let identityWidth;
  for (const [path, name, rowName, metric] of [
    ["/companies", "Companies", "Harborlight Energy", "Activity"],
    ["/fund-directory", "Funds", "Breakwater Industrial Fund I", "Strategy"],
    ["/person-directory", "People", "Iris Navarro", "Location"],
  ]) {
    await visit(page, path);
    const table = page.getByRole("table", { name, exact: true });
    const identity = table.getByRole("rowheader").filter({ has: page.getByRole("heading", { name: rowName, exact: true }) });
    await expect(identity.locator(".svdex-company-summary")).toHaveCSS("-webkit-line-clamp", "2");
    const { width } = await identity.boundingBox();
    identityWidth ??= width;
    expect(width).toBeCloseTo(identityWidth, 0);
    const column = table.getByRole("columnheader", { name: metric, exact: true });
    await column.scrollIntoViewIfNeeded();
    await expect(column).toBeInViewport();
    await fitsScreen(page);
  }
});

test("Companies and People show two-line bios and responsive facts", async ({ page, isMobile }) => {
  let companyBio;
  for (const [name, path] of [["Companies", "/company-directory"], ["People", "/person-directory"]]) {
    await visit(page, path);
    const table = page.getByRole("table", { name, exact: true });
    const row = name === "Companies" ? table.getByRole("row").filter({ has: page.getByRole("link", { name: "Harborlight Energy", exact: true }) }) : table.locator(".directory-table__row").first();
    await expect(row.getByRole("rowheader").locator(".name-wrapper .name")).toHaveCSS("font-weight", "500");
    const summary = row.locator(".svdex-company-summary");
    await expect(summary).toBeVisible();
    await expect(summary).toHaveCSS("text-overflow", "ellipsis");
    await expect(summary).toHaveCSS("-webkit-line-clamp", "2");
    const bio = await summary.evaluate(element => ({
      width: Math.round(element.getBoundingClientRect().width),
      size: getComputedStyle(element).fontSize,
      lineHeight: getComputedStyle(element).lineHeight,
    }));
    if (name === "Companies") companyBio = bio;
    else if (page.viewportSize().width >= 1200) expect(bio).toEqual(companyBio);
    await expect(row.locator(".user-image img")).toHaveCSS("width", "32px");
    if (!isMobile) expect((await row.boundingBox()).height).toBeLessThanOrEqual(72);
    if (isMobile) {
      const scroll = page.locator(".svdex-mobile-directory-scroll .horizontal-scroll-sync__content");
      await expect(scroll).toHaveCSS("scrollbar-width", "none");
      await expect(page.locator(".svdex-mobile-directory-scroll .horizontal-scroll-sync__top-scroll")).toBeHidden();
      const avatar = row.locator(".user-image");
      const identity = row.locator(".name-wrapper");
      const [avatarBefore, identityBefore] = await Promise.all([avatar.boundingBox(), identity.boundingBox()]);
      await expect(row.locator(".directory-table__label:visible")).toHaveCount(0);
      const actions = page.locator(".svdex-filter-bar__actions");
      const filter = actions.getByRole("button", { name: /^Filters/ });
      const [filterBox, searchBox] = await Promise.all([
        filter.boundingBox(), actions.getByRole("button", { name: /Search/ }).boundingBox(),
      ]);
      expect(searchBox.x + searchBox.width).toBeLessThanOrEqual(filterBox.x);
      await expectCenteredFilterIcon(filter);
      await expect(filter).toHaveText("");
      if (name === "Companies") {
        await expect(table.getByRole("columnheader", { name: "Open offerings", exact: true })).toBeVisible();
        const bidAsk = page.locator(".svdex-company-screener-toolbar").getByRole("group", { name: "Post interest", exact: true });
        await expect(bidAsk).toBeVisible();
        await expect(bidAsk.getByRole("button")).toHaveText(["Buy", "Sell"]);
        const [bidAskBox, addBox] = await Promise.all([
          bidAsk.boundingBox(),
          actions.getByRole("button", { name: "Add company", exact: true }).boundingBox(),
        ]);
        expect(bidAskBox.x + bidAskBox.width).toBeLessThanOrEqual(searchBox.x);
        expect(filterBox.x + filterBox.width).toBeLessThanOrEqual(addBox.x);
        expect(bidAskBox.y + bidAskBox.height / 2).toBeCloseTo(addBox.y + addBox.height / 2, 0);
        const tab = page.getByRole("link", { name: "All companies", exact: true });
        expect((await tab.boundingBox()).height).toBeLessThan(bidAskBox.height);
        await expect(row.getByRole("button", { name: /^(Bid|Ask)\b/ })).toHaveCount(0);
      } else {
        await expect(table.getByRole("columnheader", { name: "Current roles", exact: true })).toBeVisible();
      }
      await scroll.evaluate(el => { el.scrollLeft = el.scrollWidth; });
      const distance = await scroll.evaluate(el => el.scrollLeft);
      expect(distance).toBeGreaterThan(50);
      expect((await avatar.boundingBox()).x).toBeCloseTo(avatarBefore.x - distance, 0);
      expect((await identity.boundingBox()).x).toBeCloseTo(identityBefore.x - distance, 0);
      await expect(table.getByRole("columnheader", { name: name === "Companies" ? /Sell interest/i : "All-Time Money" })).toBeInViewport();
    } else if (name === "Companies") {
      await expect(row.locator(".svdex-directory-fact--sell_interest")).toBeVisible();
      await expect(row.locator(".svdex-directory-fact--buy_interest")).toBeVisible();
      await expect(row.getByRole("button", { name: /^(Bid|Ask)\b/ })).toHaveCount(0);
      await expect(row.locator(".svdex-directory-fact--buy_interest a")).toHaveAttribute("href", "/company/harborlight-energy#bids");
      await expect(row.locator(".svdex-directory-fact--sell_interest a")).toHaveAttribute("href", "/company/harborlight-energy#asks");
      await expect(row.getByRole("link", { name: "Theo Raman", exact: true })).toBeVisible();
      await expect(row.getByRole("link", { name: "Iris Navarro", exact: true })).toHaveAttribute("href", "/person/iris-navarro");
      const more = row.getByRole("button", { name: "Show more key people for Harborlight Energy" });
      await expect(more).toHaveText("+1");
      await expect(more).toHaveCSS("font-size", await row.locator(".svdex-reference-name").first().evaluate(element => getComputedStyle(element).fontSize));
      const [firstPerson, secondPerson] = await row.locator(".svdex-reference-line").all();
      expect((await secondPerson.boundingBox()).y).toBeGreaterThan((await firstPerson.boundingBox()).y);
      await expect(secondPerson.getByRole("button")).toHaveText("+1");
      if (!isMobile) {
        const singlePerson = table.getByRole("row").filter({ has: page.getByRole("link", { name: "Keelwind Robotics", exact: true }) });
        expect((await row.boundingBox()).height).toBeCloseTo((await singlePerson.boundingBox()).height, 0);
        const singleCell = singlePerson.locator(".svdex-directory-fact--people");
        const [singleCellBox, singleNameBox] = await Promise.all([
          singleCell.boundingBox(),
          singleCell.locator(".svdex-reference-name").boundingBox(),
        ]);
        expect(singleNameBox.x + singleNameBox.width / 2).toBeCloseTo(singleCellBox.x + singleCellBox.width / 2, 0);
        await expect(table.getByRole("columnheader", { name: "Key people", exact: true })).toHaveCSS("justify-content", "center");
        const [keyPeopleCell, firstName, secondName, moreBox] = await Promise.all([
          row.locator(".svdex-directory-fact--people").boundingBox(),
          firstPerson.locator(".svdex-reference-name").boundingBox(),
          secondPerson.locator(".svdex-reference-name").boundingBox(),
          more.boundingBox(),
        ]);
        const cellCenter = keyPeopleCell.x + keyPeopleCell.width / 2;
        expect(firstName.x + firstName.width / 2).toBeCloseTo(cellCenter, 0);
        expect((secondName.x + moreBox.x + moreBox.width) / 2).toBeCloseTo(cellCenter, 0);
      }
      await more.click();
      const keyPeople = page.getByRole("list", { name: "Key people", exact: true });
      await expect(keyPeople.getByRole("listitem")).toHaveText([
        "Theo Raman (Co-founder)", "Iris Navarro (Technical advisor)", "Nadia Serrano (Board member)",
      ]);
      await expect(keyPeople.getByRole("link", { name: /^Nadia Serrano/ })).toHaveAttribute("href", "/person/nadia-serrano");
      await page.keyboard.press("Escape");
      await expect(keyPeople).toBeHidden();
      await expect(table.getByRole("columnheader", { name: /Activity/ })).toHaveCount(0);
      const details = row.getByRole("button", { name: "Details for Harborlight Energy", exact: true });
      if (page.viewportSize().width >= 1200) {
        await expect(table.getByRole("columnheader", { name: "Sector", exact: true })).toBeVisible();
        await expect(table.getByRole("columnheader", { name: /Total funding/ })).toBeVisible();
        await expect(details).toBeHidden();
      } else {
        await expect(row.locator(".svdex-directory-fact--funding")).toBeHidden();
        await details.click();
        const facts = page.locator(".svdex-directory-compact-facts");
        await expect(facts.getByText("Energy", { exact: true })).toBeVisible();
        await expect(facts.getByText("$27M", { exact: true })).toBeVisible();
        await page.keyboard.press("Escape");
        await expect(facts).toBeHidden();
      }
      const valuation = table.getByRole("columnheader", { name: "Last valuation", exact: true });
      await expect(valuation).toHaveText("Last valuation");
      await expect(table.getByRole("columnheader").getByRole("button")).toHaveCount(0);
    } else {
      await expect(row.locator(".svdex-person-fact--location")).toBeVisible();
    }
    await fitsScreen(page);
  }
});

test("Events filters by public location on desktop and mobile", async ({ page, isMobile }) => {
  await visit(page, categoryPath("events"));
  const events = page.locator(".svdex-events-topics .topic-list-body");
  const roundtable = events.getByRole("link", { name: "Founder Roundtable on Early Financing", exact: true });
  const workshop = events.getByRole("link", { name: "Secondary Transactions Workshop", exact: true });
  await expect(roundtable).toBeVisible();
  await expect(workshop).toBeVisible();
  if (isMobile) await page.getByRole("button", { name: "Filters", exact: true }).click();
  const panel = isMobile ? page.getByRole("dialog", { name: "Filters" }) : page.getByRole("region", { name: "Event filters" });
  await expect(panel.getByRole("region", { name: "Tags", exact: true })).toHaveCount(0);
  const location = panel.getByRole("region", { name: "Location", exact: true });
  await location.locator("summary").click();
  await location.getByRole("searchbox").fill("Palo");
  await location.getByRole("menuitemradio", { name: "Palo Alto, CA", exact: true }).click();
  await expect(page).toHaveURL(url => url.searchParams.get("svdex_event_location") === "Palo Alto, CA");
  await expect(roundtable).toBeVisible();
  await expect(workshop).toHaveCount(0);
  await fitsScreen(page);
});

test("Funds show key people and link fund vehicles to their managers", async ({ page, isMobile }) => {
  await visit(page, "/fund-directory");
  await ready(page);
  await expect(page).toHaveTitle(/Funds/);
  await expect(page).toHaveURL(url => url.pathname === "/fund-directory");
  const funds = page.getByRole("table", { name: "Funds", exact: true });
  const svdex = funds.getByRole("link", { name: "SVDEX Opportunity Fund I", exact: true });
  const other = funds.getByRole("link", { name: "Breakwater Industrial Fund I", exact: true });
  await expect(svdex).toBeVisible();
  await expect(other).toBeVisible();
  await expect(funds.getByRole("columnheader").nth(1)).toHaveText("AUM");
  await expect(funds.getByRole("columnheader").nth(2)).toHaveText("Strategy");
  const aum = funds.getByRole("columnheader", { name: "AUM", exact: true });
  await expect(aum).toHaveAttribute("aria-sort", "descending");
  await aum.getByRole("button", { name: "AUM", exact: true }).click();
  await expect(aum).toHaveAttribute("aria-sort", "ascending");
  if (isMobile) {
    await expect(page.getByRole("button", { name: "Funds views: All Funds", exact: true })).toBeVisible();
    const amounts = funds.locator(".svdex-directory-fact--aum .directory-table__value--user-field");
    expect(await amounts.evaluateAll(values => values.every(value => value.scrollWidth <= value.clientWidth))).toBeTruthy();
  }
  await expect(funds.getByRole("columnheader", { name: "Key People", exact: true })).toBeAttached();
  await expect(funds.getByRole("columnheader", { name: "Buy interest" })).toBeAttached();
  await expect(funds.getByRole("columnheader", { name: "Activity" })).toBeAttached();
  await expect(funds.getByRole("columnheader", { name: /sell interest|affiliation|open offerings/i })).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Post buy interest", exact: true })).toHaveCount(0);

  const filters = isMobile ? page.getByRole("dialog", { name: "Filters" }) : page.getByRole("region", { name: "Fund filters" });
  async function openFilters() {
    if (isMobile) await page.locator(".svdex-company-screener-toolbar").getByRole("button", { name: /^Filters/ }).click();
    else if (await filters.isHidden()) await page.locator(".d-header").getByTitle("Sidebar", { exact: true }).click();
  }
  async function closeFilters() {
    if (isMobile) await filters.getByRole("button", { name: "Done", exact: true }).click();
  }
  await openFilters();
  await expect(filters.getByRole("region", { name: "Sort by" })).toBeVisible();
  await expect(filters.getByRole("button", { name: "SVDEX-affiliated", exact: true })).toHaveCount(0);
  const strategy = filters.getByRole("region", { name: "Strategy", exact: true });
  await strategy.locator("summary").click();
  await strategy.getByRole("searchbox").fill("growth");
  await strategy.getByRole("menuitemradio", { name: "Growth", exact: true }).click();
  await expect(page).toHaveURL(url => url.searchParams.get("svdex_strategy") === "Growth");
  await closeFilters();
  await expect(other).toBeVisible();
  await expect(svdex).toHaveCount(0);
  await visit(page, "/fund-directory");

  await svdex.click();
  await expect(page).toHaveURL(/\/fund\/svdex-fund-i$/);
  const fundNav = page.getByRole("navigation", { name: "Fund navigation" });
  await fundNav.getByRole("link", { name: "Offerings", exact: true }).click();
  await expect(page).toHaveURL(url => url.pathname === "/fund/svdex-fund-i" && url.searchParams.get("view") === "offerings");
  await fundNav.getByRole("link", { name: "Profile", exact: true }).click();
  const details = page.getByRole("region", { name: "Fund details" });
  await expect(details.getByText("Affiliation", { exact: true })).toBeVisible();
  await expect(page.locator(".svdex-profile-interest-actions")).toHaveCount(0);
  const managerLink = details.getByRole("link", { name: "SVDEX", exact: true });
  await expect(managerLink).toHaveAttribute("href", "/company/svdex");
  await managerLink.click();

  const managed = page.getByRole("navigation", { name: "Company navigation" }).getByRole("link", { name: "Funds", exact: true });
  await expect(managed).toBeVisible();
  await managed.click();
  await expect(page).toHaveURL(url => url.pathname === "/company/svdex" && url.searchParams.get("view") === "funds");
  if (isMobile) await expect(managed).toHaveAttribute("aria-current", "page");
  else await expect(managed).toHaveClass(/\bactive\b/);
  const managedFunds = page.getByRole("region", { name: "Managed funds" });
  await expectDirectoryRecord(managedFunds, managedFunds.getByRole("link", { name: "SVDEX Opportunity Fund I", exact: true }));
  await expect(managedFunds.getByRole("link", { name: "Breakwater Industrial Fund I", exact: true })).toHaveCount(0);
  await expect(page.getByRole("region", { name: "Fund filters" })).toHaveCount(0);
  await page.getByRole("navigation", { name: "Company navigation" }).getByRole("link", { name: "Profile", exact: true }).click();
  await expect(page.getByRole("heading", { name: "SVDEX", exact: true })).toBeVisible();
  await fitsScreen(page);
});

test("Company and People names work as headings and keyboard-accessible profile links", async ({ page }) => {
  for (const [path, directory, profilePath] of [
    ["/company-directory", "Companies", /^\/company\//],
    ["/person-directory", "People", /^\/person\//],
  ]) {
    await visit(page, path);
    const table = page.getByRole("table", { name: directory, exact: true });
    const heading = table.getByRole("rowheader").getByRole("heading", { level: 3 }).first();
    const profile = heading.getByRole("link");
    await expect(profile).toBeVisible();
    const name = (await profile.textContent()).trim();
    await profile.focus();
    await expect(profile).toBeFocused();
    await page.keyboard.press("Enter");
    await expect(page).toHaveURL(url => profilePath.test(url.pathname));
    await expect(page.getByRole("heading", { level: 1, name, exact: true })).toBeVisible();
    const nav = page.getByRole("navigation", { name: "Primary navigation" });
    if (await nav.isVisible()) await expect(nav.getByRole("link", { name: directory, exact: true })).toHaveAttribute("aria-current", "page");
  }
});

test("Back restores the Companies and People table scroll position", async ({ page }) => {
  await page.setViewportSize({ width: page.viewportSize().width, height: 325 });
  for (const [path, name] of [["/companies", "Companies"], ["/person-directory", "People"]]) {
    await visit(page, path);
    const table = page.getByRole("table", { name, exact: true });
    const link = table.locator(".name-wrapper a").last();
    await link.scrollIntoViewIfNeeded();
    await link.evaluate(element => element.addEventListener("click", () => {
      document.documentElement.dataset.directoryScrollBefore = window.scrollY;
    }, { once: true }));
    await link.click();
    await expect(page).toHaveURL(/\/(company|fund|person)\//);
    const before = await page.locator("html").getAttribute("data-directory-scroll-before");
    expect(Number(before)).toBeGreaterThan(0);
    await page.goBack();
    await expect(table).toBeVisible();
    await expect.poll(() => page.evaluate(top => {
      const max = document.documentElement.scrollHeight - innerHeight;
      return window.scrollY === Math.min(top, max);
    }, Number(before))).toBeTruthy();
  }
});

test("The company sidebar returns to the filtered directory at its previous scroll position", async ({ page, isMobile }, info) => {
  test.skip(isMobile || info.project.name !== "desktop", "The return link is in the desktop sidebar.");
  await page.setViewportSize({ width: 920, height: 325 });
  await visit(page, "/companies?name=e&order=username&asc=true");
  const source = new URL(page.url());
  source.searchParams.sort();
  const table = page.getByRole("table", { name: "Companies", exact: true });
  const scroller = page.locator(".users-directory .horizontal-scroll-sync__content");
  const profile = table.locator(".name-wrapper a[href^='/company/']").last();
  await profile.scrollIntoViewIfNeeded();
  await scroller.evaluate(element => { element.scrollLeft = 32; });
  await profile.evaluate(element => element.addEventListener("click", () => {
    document.documentElement.dataset.returnTop = window.scrollY;
    document.documentElement.dataset.returnLeft = element.closest(".horizontal-scroll-sync__content").scrollLeft;
  }, { once: true }));
  await profile.click();

  const sidebar = page.locator("#d-sidebar").getByRole("navigation", { name: "Company navigation" });
  const returnLink = sidebar.getByRole("link", { name: "Back to companies", exact: true });
  const [top, left] = await page.locator("html").evaluate(el => [Number(el.dataset.returnTop), Number(el.dataset.returnLeft)]);
  expect(top).toBeGreaterThan(0);
  expect(left).toBeGreaterThan(0);
  await sidebar.getByRole("link", { name: "Updates", exact: true }).click();
  await expect(returnLink).toBeVisible();
  await returnLink.click();
  await expect(page).toHaveURL(url => {
    url.searchParams.sort();
    return url.href === source.href;
  });
  await expect(table).toBeVisible();
  await expect.poll(() => scroller.evaluate(el => [window.scrollY, el.scrollLeft])).toEqual([top, left]);
});

test("The company sidebar returns to the person whose affiliation opened it", async ({ page }, info) => {
  test.skip(info.project.name !== "desktop", "The return link is in the desktop sidebar.");
  const profile = "/person/daniel-park";
  await visit(page, profile);
  await page.getByRole("region", { name: "Affiliations" }).getByRole("link", { name: "SVDEX", exact: true }).click();
  await expect(page).toHaveURL(/\/company\/svdex$/);

  const sidebar = page.locator("#d-sidebar").getByRole("navigation", { name: "Company navigation" });
  const back = sidebar.getByRole("link", { name: "Back to profile", exact: true });
  await expect(back).toHaveAttribute("href", profile);
  await sidebar.getByRole("link", { name: "Updates", exact: true }).click();
  const updates = page.getByRole("region", { name: "Updates", exact: true });
  await expect(updates.getByRole("columnheader", { name: "Post", exact: true })).toBeVisible();
  await expect(updates.getByRole("columnheader", { name: "Activity", exact: true })).toBeVisible();
  await expect(updates.locator(".svdex-updates-activity-header > .sr-only")).toHaveCount(0);
  await back.click();
  await expect(page).toHaveURL(url => url.pathname === profile);

  await page.goBack();
  await expect(page).toHaveURL(/\/company\/svdex\?view=updates$/);
  await expect(back).toHaveAttribute("href", profile);
});

function localMemberScript(source) {
  return execFileSync("docker", ["exec", "-i", "-u", "discourse", "miscdex-forum", "bash", "-lc",
    "cd /var/www/discourse && bundle exec rails runner --skip-executor -"], {
    input: `abort "Local browser fixtures only" unless GlobalSetting.hostname == "localhost" && SiteSetting.port.to_s == "4080"\n${source}`,
    encoding: "utf8", timeout: 25_000,
  });
}

const nativeBrowserSession = `
  def browser_session(user, password)
    app = ActionDispatch::Integration::Session.new(Rails.application)
    app.host! "localhost"
    app.remote_addr = "198.18.#{SecureRandom.random_number(256)}.#{SecureRandom.random_number(254) + 1}"
    app.get "/session/csrf.json"
    headers = { "X-CSRF-Token" => app.response.parsed_body.fetch("csrf"), "X-Requested-With" => "XMLHttpRequest" }
    app.post "/session.json", params: { login: user.username, password: password }, headers: headers
    cookie_name = Auth::DefaultCurrentUserProvider::TOKEN_COOKIE
    raise "Could not create member session" unless app.response.status == 200 && app.cookies[cookie_name].present?
    { name: cookie_name, token: app.cookies[cookie_name] }
  end
`;

async function useLocalSession(page, { name, token }) {
  await page.context().addCookies([{ name, value: encodeURIComponent(token), url: "http://localhost:4080/", httpOnly: true }]);
}

test("Staff can edit profile details and use the wrench beside the first post", async ({ page }, info) => {
  test.skip(info.project.name !== "desktop", "One local staff fixture exercises both editors.");
  test.setTimeout(75_000);
  const fixture = JSON.parse(localMemberScript(`
    ${nativeBrowserSession}
    suffix = SecureRandom.hex(4)
    password = SecureRandom.hex(24)
    username = "profile_ui_#{suffix}"
    staff = User.create!(username: username, email: "#{username}@example.invalid", password: password,
      active: true, approved: true, admin: true, trust_level: 2)
    staff.email_tokens.update_all(confirmed: true)
    profiles = DiscourseSvdex::Prototypes::CompanyProfileRecord
    company = profiles.create!(kind: "companies", slug: "editor-company-#{suffix}", name: "Fieldnote Systems", listed: true, summary: "Workflow software for field research teams.")
    person = profiles.create!(kind: "people", slug: "editor-person-#{suffix}", name: "Morgan Ellery #{suffix}", listed: true, summary: "Research and early-stage operations.")
    puts JSON.generate(id: staff.id, session: browser_session(staff, password), company: company.slug, person: person.slug, name: person.name)
  `).trim().split("\n").at(-1));
  try {
    await useLocalSession(page, fixture.session);

    await visit(page, `/company/${fixture.company}`);
    await page.getByRole("button", { name: "Edit company", exact: true }).click();
    const editor = page.getByRole("dialog", { name: "Edit company", exact: true });
    await expect(editor.getByLabel("Summary", { exact: true })).toHaveCSS("resize", "vertical");
    await editor.getByLabel("Summary", { exact: true }).fill("Research software for field teams and their partners.");
    await editor.getByLabel("Location", { exact: true }).fill("United States");
    const people = editor.getByRole("group", { name: "Key people" });
    await people.locator(".select-kit-header").click();
    await people.getByRole("menuitemradio", { name: fixture.name, exact: true }).click();
    await people.getByLabel(fixture.name, { exact: true }).fill("Founder");
    await editor.getByRole("button", { name: "Save changes" }).click();
    await expect(editor).toBeHidden();
    await expect(page.locator(".svdex-profile-key-people")).toContainText(fixture.name);
    await expect(page.locator(".svdex-profile-description")).toContainText("their partners");
    await expect(page.locator(".svdex-organization-facts")).toContainText("United States");

    await visit(page, `/person/${fixture.person}`);
    const affiliations = page.getByRole("region", { name: "Affiliations", exact: true });
    await expect(affiliations.getByRole("listitem").first()).toContainText("Fieldnote Systems · Founder · Current");
    const current = affiliations.locator(".svdex-current-affiliation");
    const roleSize = await current.evaluate(label => getComputedStyle(label.previousElementSibling).fontSize);
    await expect(current).toHaveCSS("font-size", roleSize);
    await page.getByRole("button", { name: "Edit person", exact: true }).click();
    const personEditor = page.getByRole("dialog", { name: "Edit person", exact: true });
    const background = personEditor.getByLabel("Background", { exact: true });
    await expect(background).toHaveCSS("resize", "vertical");
    await background.fill("Research lead with an operations background.");
    await personEditor.getByLabel("Past affiliations (one per line)").fill("Cedarline Systems");
    await personEditor.getByRole("button", { name: "Save changes" }).click();
    await expect(personEditor).toBeHidden();
    await expect(page.locator(".svdex-profile-description")).toContainText("operations background");
    await expect(affiliations.getByRole("listitem")).toHaveText(["Fieldnote Systems · Founder · Current", "Cedarline Systems"]);

    const phone = await page.context().browser().newPage({
      baseURL: "http://localhost:4080", storageState: await page.context().storageState(),
      viewport: { width: 320, height: 760 }, isMobile: true, hasTouch: true,
    });
    try {
      for (const [path, label, file] of [["/person/iris-navarro", "Edit person", "person"], ["/company/keelwind-robotics", "Edit company", "company"]]) {
        await visit(phone, path);
        const header = phone.locator(".svdex-independent-company-header");
        await expect(header.getByRole("link", { name: "Related topics", exact: true })).toHaveCount(0);
        await expect(header.getByRole("button", { name: label, exact: true })).toHaveCount(0);
        const tools = phone.getByRole("group", { name: "Profile actions" });
        const related = tools.getByRole("link", { name: "Related topics", exact: true });
        const edit = tools.getByRole("button", { name: label, exact: true });
        await expect(related).toHaveAttribute("href", /\/tag\//);
        const [content, actions, relatedBox, editBox] = await Promise.all([
          phone.locator(".user-content").boundingBox(), tools.boundingBox(), related.boundingBox(), edit.boundingBox(),
        ]);
        expect(actions.y).toBeGreaterThanOrEqual(content.y + content.height);
        expect(relatedBox.y).toBeCloseTo(editBox.y, 0);
        await fitsScreen(phone);
        await tools.scrollIntoViewIfNeeded();
        await phone.screenshot({ path: info.outputPath(`${file}-profile-tools-mobile.png`), animations: "disabled" });
        await edit.click();
        const modal = phone.getByRole("dialog", { name: label, exact: true });
        await expect(modal).toBeVisible();
        await modal.getByRole("button", { name: "Cancel", exact: true }).click();
      }
    } finally {
      await phone.close();
    }

    await visit(page, "/updates");
    await page.locator(".topic-list-item").filter({ hasText: "Relayframe Systems rolls out offline maintenance reporting" }).locator("a.raw-topic-link").click();
    const wrench = page.locator(".nested-view__op-menu .svdex-inline-topic-admin");
    await expect(wrench).toBeVisible();
    await expect(page.locator(".nested-view__topic-map:visible, #topic-footer-buttons:visible")).toHaveCount(0);
    await wrench.click();
    await expect(page.locator(".topic-admin-multi-select")).toBeVisible();
  } finally {
    localMemberScript(`
      DiscourseSvdex::Prototypes::CompanyProfileRecord.where(slug: [${JSON.stringify(fixture.company)}, ${JSON.stringify(fixture.person)}]).destroy_all
      User.find_by(id: ${fixture.id})&.destroy!
    `);
  }
});

test("Add person submits to private staff review and members cannot edit profiles", async ({ page }, info) => {
  test.skip(info.project.name !== "desktop", "The signed-in fixture covers both layouts.");
  test.setTimeout(75_000);
  const fixture = JSON.parse(localMemberScript(`
    ${nativeBrowserSession}
    suffix = SecureRandom.hex(4)
    password = SecureRandom.hex(24)
    accounts = [false, true].map do |staff|
      username = "pp_#{staff ? 'staff' : 'user'}_#{suffix}"
      user = User.create!(username: username, email: "#{username}@example.invalid", password: password,
        active: true, approved: true, admin: staff, trust_level: 2)
      user.email_tokens.update_all(confirmed: true)
      user
    end
    profiles = DiscourseSvdex::Prototypes::CompanyProfileRecord
    company = profiles.where(kind: "companies", listed: true).first!
    person = profiles.where(kind: "people", listed: true).first!
    puts JSON.generate(ids: accounts.map(&:id), sessions: accounts.map { |user| browser_session(user, password) },
      company: company.slug, person: person.slug, name: "Jamie Chen #{suffix}")
  `).trim().split("\n").at(-1));
  try {
    await useLocalSession(page, fixture.sessions[0]);
    for (const [type, slug] of [["company", fixture.company], ["person", fixture.person]]) {
      await visit(page, `/${type}/${slug}`);
      await expect(page.getByRole("button", { name: `Edit ${type}`, exact: true })).toHaveCount(0);
      const result = await page.evaluate(async ({ type, slug }) => {
        const { csrf } = await (await fetch("/session/csrf.json", {
          headers: { "X-Requested-With": "XMLHttpRequest" },
        })).json();
        const endpoint = `/${type}-profiles/${slug}.json`;
        const headers = { "X-Requested-With": "XMLHttpRequest" };
        const profile = await (await fetch(endpoint, { headers })).json();
        const response = await fetch(endpoint, {
          method: "PUT",
          headers: { ...headers, "X-CSRF-Token": csrf, "Content-Type": "application/json" },
          body: JSON.stringify({ profile: {} }),
        });
        return { editor: profile.editor, status: response.status };
      }, { type, slug });
      expect(result.editor).toBeUndefined();
      expect(result.status).toBe(403);
    }

    await visit(page, "/person-directory");
    await page.getByRole("button", { name: "Add person", exact: true }).click();
    const form = page.getByRole("dialog", { name: "Add person", exact: true });
    await expect(form).toBeVisible();
    await expect(form.getByRole("searchbox")).toHaveCount(0);
    await expect(form.getByText("An eligible discovery may qualify for future SVDEX sponsor carry if a program is approved.", { exact: true })).toBeVisible();
    await expect(form.getByRole("button", { name: /my reports|review reports|request a profile|report a discovery/i })).toHaveCount(0);
    await expect(page.locator("#reply-control")).toBeHidden();
    await form.getByLabel("Person’s name").fill(fixture.name);
    await form.getByLabel("Background and current role").fill("Works on industrial software.");
    await form.getByLabel("Source link (optional)").fill("https://example.com/jamie");

    const submitted = page.waitForResponse(response =>
      response.url().endsWith("/discovery-reports.json") && response.request().method() === "POST"
    );
    await form.getByRole("button", { name: "Submit for review", exact: true }).click();
    const response = await submitted;
    expect(response.ok(), await response.text()).toBeTruthy();
    await expect(form.getByRole("status")).toHaveText("Submitted for private review.");
    const report = await response.json();
    await expect(form.locator("code")).toHaveText(report.reference);
    await form.getByRole("button", { name: "Done", exact: true }).click();
    await visit(page, "/company-directory");
    await page.getByRole("button", { name: "Add company", exact: true }).click();
    const companyForm = page.getByRole("dialog", { name: "Add company", exact: true });
    await expect(companyForm.getByRole("searchbox")).toHaveCount(0);
    await companyForm.getByLabel("Company name", { exact: true }).fill("Northstar Instruments");
    await companyForm.getByLabel("Details").fill("Please review this existing directory record.");
    await companyForm.getByRole("button", { name: "Submit for review", exact: true }).click();
    await expect(companyForm.getByRole("status")).toHaveText("Submitted for private review.");
    await companyForm.getByRole("button", { name: "Done", exact: true }).click();

    await visit(page, "/fund-directory");
    await page.getByRole("button", { name: "Add fund", exact: true }).click();
    const fundForm = page.getByRole("dialog", { name: "Add fund", exact: true });
    await expect(fundForm.getByRole("searchbox")).toHaveCount(0);
    await expect(fundForm.getByLabel("Fund name", { exact: true })).toBeVisible();
    await fundForm.getByRole("button", { name: "Cancel", exact: true }).click();

    const phone = await page.context().browser().newPage({
      baseURL: "http://localhost:4080", storageState: await page.context().storageState(),
      viewport: { width: 320, height: 760 }, isMobile: true, hasTouch: true,
    });
    const reviewer = await page.context().browser().newPage({ baseURL: "http://localhost:4080" });
    try {
      await visit(phone, "/person-directory");
      await phone.getByRole("button", { name: "Add person", exact: true }).click();
      const mobileForm = phone.getByRole("dialog", { name: "Add person", exact: true });
      await expect(mobileForm.getByLabel("Background and current role")).toBeVisible();
      await expect(mobileForm.getByRole("button", { name: "Submit for review" })).toBeVisible();
      await fitsScreen(phone);
      await phone.screenshot({ path: info.outputPath("add-person-phone.png"), animations: "disabled" });

      await useLocalSession(reviewer, fixture.sessions[1]);
      await visit(reviewer, "/review");
      await reviewer.locator(".expand-secondary-filters").click();
      await reviewer.getByRole("button", { name: "Directory and offering submissions", exact: true }).click();
      const queue = reviewer.getByRole("dialog", { name: "Directory and offering submissions" });
      const submission = queue.getByRole("listitem").filter({ hasText: fixture.name });
      await submission.getByRole("button", { name: "Review", exact: true }).click();
      await expect(queue.getByText("Works on industrial software.")).toBeVisible();
    } finally {
      await phone.close();
      await reviewer.close();
    }
  } finally {
    localMemberScript(`
      DiscourseSvdex::DiscoveryReport.where(user_id: ${JSON.stringify(fixture.ids)}).delete_all
      User.where(id: ${JSON.stringify(fixture.ids)}).destroy_all
    `);
  }
});

test("Updates supports Latest and Following on desktop and mobile", async ({ page }, info) => {
  test.skip(info.project.name !== "desktop", "The signed-in fixture covers both layouts.");
  test.setTimeout(90_000);
  const output = localMemberScript(`
    ${nativeBrowserSession}
    username = "updates_#{SecureRandom.hex(4)}"
    password = SecureRandom.hex(24)
    user = User.create!(username: username, email: "#{username}@example.invalid",
      password: password, active: true, approved: true, moderator: true, trust_level: 2)
    user.email_tokens.update_all(confirmed: true)
    user.user_option.update!(chat_enabled: true)
    read_topic = Topic.find_by!(title: "Relayframe Systems rolls out offline maintenance reporting")
    TopicUser.change(user.id, read_topic.id, last_read_post_number: read_topic.highest_post_number)
    puts JSON.generate(id: user.id, username: username, session: browser_session(user, password))
  `);
  const user = JSON.parse(output.trim().split("\n").at(-1));
  try {
    await useLocalSession(page, user.session);
    await visit(page, "/company/keelwind-robotics");
    const follow = page.getByRole("button", { name: "Follow updates", exact: true });
    await expect(follow).toHaveAttribute("aria-pressed", "false");
    await follow.click();
    await expect(follow).toHaveAttribute("aria-pressed", "true");
    await visit(page, "/companies");
    const companySidebar = page.locator("#d-sidebar");
    const createCompany = companySidebar.getByRole("button", { name: "Add company", exact: true });
    const companySearchHeading = companySidebar.getByRole("heading", { name: "Search", exact: true });
    const [createBox, searchBox] = await Promise.all([createCompany.boundingBox(), companySearchHeading.boundingBox()]);
    const directorySearchGap = searchBox.y - createBox.y - createBox.height;
    const phone = await page.context().browser().newPage({
      baseURL: "http://localhost:4080", storageState: await page.context().storageState(),
      viewport: { width: 320, height: 760 }, isMobile: true, hasTouch: true,
    });
    try {
      await visit(phone, "/company/harborlight-energy");
      const mobileFollow = phone.getByRole("button", { name: "Follow updates", exact: true });
      await expect(mobileFollow).toHaveAttribute("aria-pressed", "false");
      const heading = phone.locator(".svdex-independent-company-header");
      const logo = heading.locator(".svdex-profile-logo");
      const keyPeople = heading.locator(".svdex-profile-key-people");
      await expect(logo).toBeVisible();
      await expect(keyPeople).toBeVisible();
      const [beforeLogo, beforePeople] = await Promise.all([logo.boundingBox(), keyPeople.boundingBox()]);
      await mobileFollow.click();
      await expect(mobileFollow).toHaveAttribute("aria-pressed", "true");
      const [afterLogo, afterPeople] = await Promise.all([logo.boundingBox(), keyPeople.boundingBox()]);
      expect(afterLogo).toEqual(beforeLogo);
      expect(afterPeople).toEqual(beforePeople);
      await mobileFollow.click();
      await expect(mobileFollow).toHaveAttribute("aria-pressed", "false");
      await visit(phone, "/person/iris-navarro");
      await expect(mobileFollow).toHaveAttribute("aria-pressed", "false");
      const personLogo = await logo.boundingBox();
      expect(personLogo).not.toBeNull();
      await mobileFollow.click();
      await expect(mobileFollow).toHaveAttribute("aria-pressed", "true");
      expect(await logo.boundingBox()).toEqual(personLogo);
      await mobileFollow.click();
      await expect(mobileFollow).toHaveAttribute("aria-pressed", "false");
      for (const screen of [page, phone]) {
        await visit(screen, "/updates");
        await expect(screen).toHaveTitle(/Updates/);
        const row = screen.locator(".svdex-updates-list .topic-list-item", { hasText: "Relayframe Systems rolls out offline maintenance reporting" });
        await expect(row).toHaveClass(/\bvisited\b/);
        const [readColor, unreadColor] = await row.locator(".raw-topic-link").evaluate(link => {
          const item = link.closest(".topic-list-item");
          const read = getComputedStyle(link).color;
          item.classList.remove("visited");
          const unread = getComputedStyle(link).color;
          item.classList.add("visited");
          return [read, unread];
        });
        expect(readColor).not.toBe(unreadColor);
        await expect(row.locator(".svdex-feed-bookmark")).toHaveCount(0);
        const [timeBox, repliesBox] = await Promise.all([
          row.locator(".svdex-updates-activity-time").boundingBox(), row.locator(".svdex-updates-activity-replies").boundingBox(),
        ]);
        expect(timeBox.y + timeBox.height).toBeLessThanOrEqual(repliesBox.y);
        const sidebar = screen.locator(screen === phone ? ".sidebar-hamburger-dropdown" : "#d-sidebar");
        if (screen === phone) {
          const hamburger = screen.getByRole("button", { name: "Navigation menu", exact: true });
          const settings = screen.locator(".d-header").getByRole("link", { name: "Settings", exact: true });
          await expect(settings).toHaveAttribute("href", `/u/${user.username}/preferences`);
          const [gear, menuBox] = await Promise.all([settings.boundingBox(), hamburger.boundingBox()]);
          expect(gear.x + gear.width).toBeLessThanOrEqual(menuBox.x);
          await hamburger.click();
        }
        else if (await sidebar.isHidden()) await screen.locator(".d-header").getByTitle("Sidebar", { exact: true }).click();
        const primaryLinks = /^\s*(Companies|Funds|Events|People|Programs|Updates|Messages)\s*$/;
        const personal = sidebar.getByRole("link").filter({ hasNotText: primaryLinks });
        await expect(sidebar.getByRole("link", { name: "My posts", exact: true })).toHaveCount(0);
        if (screen === phone) {
          await expect(sidebar.getByRole("link", { name: primaryLinks })).toHaveText([
            "Companies", "Funds", "People", "Programs", "Events", "Updates", "Messages",
          ]);
          await expect(sidebar.getByRole("link", { name: "My Listings", exact: true })).toHaveCount(0);
          await expect(sidebar.getByRole("link", { name: "Profile", exact: true })).toHaveCount(0);
        } else {
          await expect(personal).toHaveText(["My replies", "Read", "My likes", "Bookmarks", "Notifications"]);
          const [readBox, headingBox] = await Promise.all([
            sidebar.getByRole("link", { name: "Notifications", exact: true }).boundingBox(),
            sidebar.getByRole("heading", { name: "Search", exact: true }).boundingBox(),
          ]);
          expect(headingBox.y - readBox.y - readBox.height).toBeCloseTo(directorySearchGap, 0);
        }
        const activityLinks = /^(My replies|Read|My likes|Bookmarks|Notifications)$/;
        const activityLabels = ["My replies", "Read", "My likes", "Bookmarks", "Notifications"];
        await expect(sidebar.getByRole("link", { name: activityLinks })).toHaveText(activityLabels);
        await expect(sidebar.getByRole("link", { name: "Settings", exact: true })).toHaveCount(0);
        await expect(sidebar.getByRole("button", { name: "More", exact: true })).toHaveCount(0);
        await expect(sidebar.getByRole("button", { name: "New post", exact: true })).toHaveCount(0);
        const search = sidebar.getByRole("textbox", { name: "Search posts" });
        const filters = sidebar.getByRole("region", { name: "Latest filters" });
        if (screen === phone) {
          await expect(search).toHaveCount(0);
          await expect(filters).toHaveCount(0);
        } else {
          await expect(search).toBeVisible();
          await expect(filters.getByRole("heading", { name: "Sort by" })).toHaveCount(0);
        }
        await screen.screenshot({ path: info.outputPath(screen === phone ? "updates-sidebar-mobile.png" : "updates-sidebar-desktop.png"), animations: "disabled" });
        await sidebar.getByRole("link", { name: "My replies", exact: true }).click();
        await expect(screen).toHaveURL(url => url.pathname === `/u/${user.username}/activity/replies`);
        await expect(screen.locator("#main-outlet .user-main")).toBeVisible();
        if (screen === phone) await screen.getByRole("button", { name: "Navigation menu", exact: true }).click();
        await expect(sidebar.getByRole("link", { name: /^(Profile|My posts|Invite)$/i })).toHaveCount(0);
        await expect(sidebar.getByRole("link", { name: activityLinks })).toHaveText(activityLabels);
        await expect(sidebar.getByRole("link", { name: "My likes", exact: true })).toHaveAttribute("href", `/u/${user.username}/activity/likes-given`);
        await expect(sidebar.getByRole("link", { name: "Settings", exact: true })).toHaveCount(0);
        if (screen === phone) {
          const links = (await sidebar.getByRole("link").allTextContents()).map(text => text.trim());
          for (const path of ["/companies", categoryPath("events"), "/chat/direct-messages", "/person-directory"]) {
            await visit(screen, path);
            await screen.getByRole("button", { name: "Navigation menu", exact: true }).click();
            await expect(sidebar.getByRole("link", { name: "My posts", exact: true })).toHaveCount(0);
            await expect(sidebar.getByRole("link").filter({ hasNotText: /^\s*(Profile|My posts|Settings|Invite)\s*$/ })).toHaveText(links);
            await expect(sidebar.getByRole("heading", { name: "Sort by" })).toHaveCount(0);
          }
        }
        await visit(screen, "/updates");

        const newPost = screen.getByRole("button", { name: "New post", exact: true });
        await expect(newPost).toHaveCount(0);
        const navigation = screen.locator("#navigation-bar");
        if (screen === phone) await navigation.getByRole("button", { name: "Latest", exact: true }).click();
        const views = screen === phone ? screen.locator(".list-control-toggle-link-content:visible") : navigation;
        await expect(views.getByRole("link")).toHaveText(["Latest", "Following"]);
        await views.getByRole("link", { name: "Following", exact: true }).click();
        await expect(screen).toHaveURL(url => url.searchParams.get("svdex_topics") === "following");
        await expect(screen.locator(".svdex-updates-list .raw-topic-link", { hasText: "Keelwind starts the weld inspection phase" })).toBeVisible();
        await expect(screen.locator(".svdex-updates-list .raw-topic-link", { hasText: "Interested in $250K of Keelwind Series A preferred" })).toBeVisible();
        await expect(screen.locator(".svdex-updates-list .topic-list-item", { hasText: "Harborlight adds standalone battery projects" })).toHaveCount(0);
        await fitsScreen(screen);
        if (screen === page) {
          const topic = screen.locator(".svdex-updates-list .raw-topic-link", { hasText: "Keelwind starts the weld inspection phase" });
          await topic.click();
          await expect(screen.locator("#topic .cooked").first()).toBeVisible();
          await expect(screen.getByRole("button", { name: /bookmark/i }).filter({ visible: true })).toHaveCount(0);
        }
      }
    } finally {
      await phone.close();
    }
  } finally {
    localMemberScript(`
      member = User.find_by(id: ${user.id})
      member&.destroy!
    `);
  }
});

test("Historical offers remain accessible through native private topics", async ({ page, request }, info) => {
  test.skip(info.project.name !== "desktop", "Native private topic permissions are checked once.");
  test.setTimeout(65_000);
  const fixture = JSON.parse(localMemberScript(`
    ${nativeBrowserSession}
    suffix = SecureRandom.hex(4)
    password = SecureRandom.hex(24)
    accounts = %w[histfrom histto histother].map do |prefix|
      username = "#{prefix}_#{suffix}"
      user = User.create!(username: username, email: "#{username}@example.invalid", password: password,
        active: true, approved: true, trust_level: 2)
      user.email_tokens.update_all(confirmed: true)
      user.user_option.update!(chat_enabled: true)
      user
    end
    title = "Historical proposal #{suffix}"
    topic = PostCreator.create!(accounts[0], archetype: Archetype.private_message, target_user_ids: [accounts[1].id],
      title: title, raw: "Existing private discussion about the terms of a listing.", skip_jobs: true).topic
    topic.upsert_custom_fields("svdex_listing_conversation_kind" => "offer")
    sender_guardian = accounts[0].guardian
    abort "Legacy offer allows inviting new users" if sender_guardian.can_invite_to?(topic)
    abort "Legacy offer allows inviting a group" if sender_guardian.can_invite_group_to_private_message?(Group.find(Group::AUTO_GROUPS.fetch(:staff)), topic)
    puts JSON.generate(sessions: accounts.map { |user| browser_session(user, password) },
      users: accounts.map(&:username), ids: accounts.map(&:id), url: topic.relative_url, title: title)
  `).trim().split("\n").at(-1));
  try {
    await useLocalSession(page, fixture.sessions[0]);
    const history = "/u/" + fixture.users[0] + "/messages";
    await visit(page, "/chat/direct-messages");
    await expect(page.locator("#d-sidebar").getByRole("link", { name: "Private topics", exact: true })).toHaveCount(0);
    await visit(page, history);
    await expect(page).toHaveURL(url => url.pathname.startsWith(history));
    await page.getByRole("link", { name: "Sent", exact: true }).click();
    await expect(page).toHaveURL(url => url.pathname === history + "/sent");
    const sent = page.getByRole("link", { name: fixture.title });
    await expect(sent).toBeVisible();
    await sent.click();
    await expect(page.getByText("Existing private discussion about the terms of a listing.")).toBeVisible();
    expect((await request.get(fixture.url + ".json", { maxRedirects: 0 })).ok()).toBeFalsy();

    const recipient = await page.context().browser().newPage({ baseURL: "http://localhost:4080" });
    const outsider = await page.context().browser().newPage({ baseURL: "http://localhost:4080" });
    try {
      await useLocalSession(recipient, fixture.sessions[1]);
      await visit(recipient, "/u/" + fixture.users[1] + "/messages");
      await expect(recipient).toHaveURL(url => url.pathname.startsWith("/u/" + fixture.users[1] + "/messages"));
      await expect(recipient.getByRole("link", { name: fixture.title })).toBeVisible();
      await useLocalSession(outsider, fixture.sessions[2]);
      expect((await outsider.request.get(fixture.url + ".json", { maxRedirects: 0 })).ok()).toBeFalsy();
    } finally {
      await recipient.close();
      await outsider.close();
    }
  } finally {
    localMemberScript(`
      User.where(id: ${JSON.stringify(fixture.ids)}).find_each do |member|
        UserDestroyer.new(Discourse.system_user).destroy(member, { delete_posts: true, context: "SVDEX historical conversation fixture" })
      end
    `);
  }
});

test("Messages finds recipients and links to all users", async ({ page }, info) => {
  test.skip(info.project.name !== "desktop", "The same signed-in fixture covers both layouts.");
  test.setTimeout(60_000);
  const output = localMemberScript(`
    ${nativeBrowserSession}
    suffix = SecureRandom.hex(4)
    password = SecureRandom.hex(24)
    users = %w[chatqa chattarget].map do |prefix|
      username = "#{prefix}_#{suffix}"
      user = User.create!(username: username, email: "#{username}@example.invalid",
        password: password, active: true, approved: true, trust_level: 2)
      user.email_tokens.update_all(confirmed: true)
      user.user_option.update!(chat_enabled: true)
      user
    end
    Chat::CategoryChannel.find_by!(name: "Lounge").add(users.first)
    post = PostCreator.create!(users.last, title: "Interest in a preferred holding #{suffix}",
      raw: "I’m interested in discussing preferred shares with an existing holder.",
      category: Category.find_by!(slug: "interest").id, tags: ["buy-interest"], skip_validations: true, skip_jobs: true)
    puts JSON.generate(ids: users.map(&:id), usernames: users.map(&:username),
      topic_path: post.topic.relative_url, session: browser_session(users.first, password))
  `);
  const { ids, usernames, topic_path, session } = JSON.parse(output.trim().split("\n").at(-1));
  try {
    await useLocalSession(page, session);
    const phone = await page.context().browser().newPage({
      baseURL: "http://localhost:4080",
      storageState: await page.context().storageState(),
      viewport: { width: 320, height: 760 }, isMobile: true, hasTouch: true,
    });
    try {
      for (const screen of [page, phone]) {
        const tabRole = screen === phone ? "button" : "link";
        await visit(screen, "/companies");
        const companyTab = screen.getByRole("navigation", { name: "Companies views" }).getByRole("link", { name: "All companies", exact: true });
        if (screen === phone) await expect(companyTab).toHaveCount(0);
        else await expect(companyTab).toBeVisible();
        const companyTabBox = screen === phone ? null : await companyTab.boundingBox();
        await visit(screen, "/latest");
        const feedTab = screen.locator("#navigation-bar").getByRole(tabRole, { name: "Latest", exact: true });
        await expect(feedTab).toBeVisible();
        const feedTabBox = await feedTab.boundingBox();
        if (companyTabBox) {
          expect(feedTabBox.x).toBeCloseTo(companyTabBox.x, 0);
          expect(feedTabBox.y).toBeCloseTo(companyTabBox.y, 0);
        }

        await visit(screen, "/chat/direct-messages");
        const views = screen.getByRole("navigation", { name: "Chat views" });
        const messagesTab = views.getByRole("link", { name: "Messages", exact: true });
        await expect(messagesTab).toBeVisible();
        const messagesTabBox = await messagesTab.boundingBox();
        if (companyTabBox) {
          expect(messagesTabBox.x).toBeCloseTo(feedTabBox.x, 0);
          expect(messagesTabBox.y).toBeCloseTo(companyTabBox.y, 0);
        } else {
          expect(messagesTabBox.x).toBeCloseTo(0, 0);
        }
        const body = screen.locator(".svdex-chat-panel__body");
        const chatPanel = screen.locator(".svdex-chat-panel");
        await expect(chatPanel).toHaveCSS("border-width", "0px");
        await expect(body).toHaveCSS("overflow-y", "auto");
        const bodyBox = await body.boundingBox();
        const footer = screen.locator("#main-chat-outlet .c-footer");
        const bottom = await footer.isVisible() ? (await footer.boundingBox()).y : screen.viewportSize().height;
        expect(bodyBox.y + bodyBox.height).toBeCloseTo(bottom, 0);

        const channels = views.getByRole("link", { name: "Channels", exact: true });
        await channels.click();
        await expect(body.getByRole("link", { name: /Lounge/ })).toBeVisible();
        if (screen === phone) await messagesTab.click();
        const findPeople = views.getByRole("button", { name: "Find people", exact: true });
        await expect(findPeople).toBeVisible();
        await findPeople.click();
        await expect(findPeople).toHaveAttribute("aria-pressed", "true");
        await expect(channels).not.toHaveAttribute("aria-current", "page");
        const people = screen.getByRole("region", { name: "Find people", exact: true });
        const search = people.getByRole("textbox", { name: "Search people", exact: true });
        await expect(search).toBeVisible();
        await fitsScreen(screen);
        await search.fill(usernames[1]);
        const recipient = people.getByRole("button", { name: `Message ${usernames[1]}`, exact: true });
        const allUsers = people.getByRole("link", { name: "All users", exact: true });
        await expect(recipient).toBeVisible();
        await expect(views).toBeInViewport({ ratio: 1 });
        const [panelBox, tabBox] = await Promise.all([people.boundingBox(), findPeople.boundingBox()]);
        expect(tabBox.x + tabBox.width).toBeLessThanOrEqual(panelBox.x + panelBox.width);
        await expect(search).toBeInViewport({ ratio: 1 });
        await expect(allUsers).toBeInViewport({ ratio: 1 });
        await expect(allUsers).toHaveAttribute("href", "/u");
        await screen.screenshot({ path: info.outputPath(screen === page ? "find-people-desktop.png" : "find-people-mobile.png") });
        if (screen === page) {
          await allUsers.click();
          await expect(screen).toHaveURL(/\/u(?:\?.*)?$/);
          await expect(screen.locator(".users-directory")).toBeVisible();
        } else {
          await recipient.click();
          await expect(screen).toHaveURL(/\/chat\/c\//);
          const back = screen.locator(".d-header").getByRole("link", { name: "Back", exact: true });
          await expect(back).toHaveAttribute("href", "/chat/direct-messages");
          await expect(screen.locator(".c-routes.--channel .c-navbar__back-button")).toBeHidden();
          await back.click();
          await expect(screen).toHaveURL(/\/chat\/direct-messages$/);

          await visit(screen, `${topic_path}?sort=top`);
          const message = screen.locator(".svdex-listing-contact").getByRole("button", { name: "Message", exact: true });
          await expect(message).toBeVisible();
          const topicURL = new URL(screen.url());
          await message.click();
          await expect(screen).toHaveURL(/\/chat\/c\//);
          await expect(back).toHaveAttribute("href", topicURL.pathname + topicURL.search + topicURL.hash);
          await screen.screenshot({ path: info.outputPath("conversation-back-mobile.png") });
          await back.click();
          await expect(screen).toHaveURL(topicURL.href);
        }
      }
    } finally {
      await phone.close();
    }
  } finally {
    localMemberScript(`
      users = User.where(id: ${JSON.stringify(ids.map(Number))}).select do |user|
        user.username.match?(/\\A(?:chatqa|chattarget)_[a-f0-9]{8}\\z/) && user.email.end_with?("@example.invalid")
      end
      if users.size == 2
        dm = Chat::DirectMessage.for_user_ids(users.map(&:id))
        channel = dm&.direct_message_channel
        if dm && !channel&.chat_messages&.exists?
          ActiveRecord::Base.transaction do
            if channel
              Jobs::Chat::ChannelDelete.new.execute(chat_channel_id: channel.id)
              channel.destroy!
            end
            Chat::DirectMessageUser.where(direct_message_channel_id: dm.id).delete_all
            dm.destroy!
          end
        end
      end
      users.each { |user| UserDestroyer.new(Discourse.system_user).destroy(user, delete_posts: true, context: "Local chat browser fixture") }
    `);
  }
});

test("A linked People profile opens native Chat and keeps a profile fallback", async ({ page }, info) => {
  test.skip(info.project.name !== "desktop", "The signed-in fixture verifies both widths.");
  test.setTimeout(60_000);
  const fixture = JSON.parse(localMemberScript(`
    ${nativeBrowserSession}
    suffix = SecureRandom.hex(4)
    password = SecureRandom.hex(24)
    users = %w[profileqa profiledm].map do |prefix|
      username = "#{prefix}_#{suffix}"
      user = User.create!(username: username, email: "#{username}@example.invalid", password: password,
        active: true, approved: true, trust_level: 2)
      user.email_tokens.update_all(confirmed: true)
      user.user_option.update!(chat_enabled: true)
      user
    end
    profile = DiscourseSvdex::Prototypes::CompanyProfileRecord.create!(name: "Morgan Wells", slug: "morgan-wells-#{suffix}",
      kind: "people", listed: true, official_account_id: users.last.id)
    puts JSON.generate(profile_id: profile.id, path: profile.profile_url,
      recipient_url: users.last.relative_url, user_ids: users.map(&:id), session: browser_session(users.first, password))
  `).trim().split("\n").at(-1));
  try {
    await visit(page, fixture.path);
    const actions = page.locator(".svdex-independent-company-header .svdex-independent-company-actions");
    const message = actions.getByRole("button", { name: "Message", exact: true });
    const profileLink = actions.getByRole("link", { name: "User profile", exact: true });
    await expect(profileLink).toHaveAttribute("href", fixture.recipient_url);
    await expect(message).toHaveCount(0);

    await useLocalSession(page, fixture.session);
    await visit(page, fixture.path);
    await expect(message).toBeVisible();
    await expect(message.getByText("Message", { exact: true })).toBeVisible();

    const phone = await page.context().browser().newPage({
      baseURL: "http://localhost:4080", storageState: await page.context().storageState(),
      viewport: { width: 320, height: 760 }, isMobile: true, hasTouch: true,
    });
    try {
      await visit(phone, fixture.path);
      const mobileMessage = phone.getByRole("button", { name: "Message", exact: true });
      await expect(mobileMessage).toBeVisible();
      await expect(mobileMessage.getByText("Message", { exact: true })).toBeHidden();
      await expect(mobileMessage.locator(".d-icon")).toBeVisible();
      await fitsScreen(phone);
      await phone.screenshot({ path: info.outputPath("person-message-mobile.png"), animations: "disabled" });
    } finally {
      await phone.close();
    }

    await page.screenshot({ path: info.outputPath("person-message-desktop.png"), animations: "disabled" });
    await message.click();
    await expect(page).toHaveURL(/\/chat\/c\//);
    await expect(page.locator(".chat-composer__input")).toHaveValue("");

    localMemberScript(`User.find(${Number(fixture.user_ids[1])}).user_option.update!(allow_private_messages: false)`);
    await visit(page, fixture.path);
    await expect(profileLink).toHaveAttribute("href", fixture.recipient_url);
    await expect(message).toHaveCount(0);
  } finally {
    localMemberScript(`
      profile = DiscourseSvdex::Prototypes::CompanyProfileRecord.find(${Number(fixture.profile_id)})
      profile.destroy! if profile.slug.start_with?("morgan-wells-")
      User.where(id: ${JSON.stringify(fixture.user_ids)}).find_each do |user|
        UserDestroyer.new(Discourse.system_user).destroy(user, delete_posts: true, context: "Local profile message check")
      end
    `);
  }
});

test("A saved secondary view submits a structured offering for native review", async ({ page }, info) => {
  test.skip(info.project.name !== "desktop", "Native sign-in fixture runs once.");
  test.setTimeout(60_000);
  const output = localMemberScript(`
    ${nativeBrowserSession}
    suffix = SecureRandom.hex(4)
    password = SecureRandom.hex(24)
    member = User.create!(username: "svdex_test_#{suffix}", email: "svdex_test_#{suffix}@example.invalid",
      password: password, active: true, approved: true, trust_level: 2)
    member.email_tokens.update_all(confirmed: true)
    puts JSON.generate(id: member.id, suffix: suffix, session: browser_session(member, password))
  `);
  const member = JSON.parse(output.trim().split("\n").at(-1));
  try {
    await useLocalSession(page, member.session);
    await visit(page, `${categoryPath("offerings")}?svdex_deal_type=secondary`);
    await page.getByRole("button", { name: "Add secondary", exact: true }).click();
    const form = page.getByRole("dialog", { name: "Add secondary", exact: true });
    await expect(form.locator("#svdex-security-deal-type")).toContainText("Secondary sale");
    await expect(page.locator("#reply-control")).toBeHidden();
    await form.getByLabel("Offering name", { exact: true }).fill(`Existing preferred shares ${member.suffix}`);
    await expect(form.locator("#svdex-security-instrument")).toContainText("Equity");
    await form.getByLabel("Summary", { exact: true }).fill("Inspection and maintenance software for industrial systems.");
    await form.getByLabel("Additional information", { exact: true }).fill("An existing holder is considering a transfer of preferred shares, subject to approval.");
    await form.getByText("Financial terms", { exact: true }).click();
    await form.getByLabel("Target", { exact: true }).fill("USD 250000");
    const submitted = page.waitForResponse(response => response.request().method() === "POST" && new URL(response.url()).pathname === "/posts.json", { timeout: 10_000 });
    await form.getByRole("button", { name: "Add secondary", exact: true }).click();
    const response = await submitted;
    expect(response.ok(), await response.text()).toBe(true);
    expect(await response.json()).toMatchObject({ action: "enqueued" });
    await expect(form.getByRole("status")).toHaveText("Your offering was submitted for review.");
    const fields = JSON.parse(localMemberScript(`
      queued = ReviewableQueuedPost.find_by!(target_created_by_id: ${Number(member.id)})
      puts JSON.generate(category: queued.category_id, expected_category: SiteSetting.svdex_public_offerings_category_id,
        deal_type: queued.payload["svdex_deal_type"], amount: queued.payload["svdex_offering_size"])
    `).trim().split("\n").at(-1));
    expect(fields).toMatchObject({ category: Number(fields.expected_category), deal_type: "secondary", amount: "USD 250000" });
  } finally {
    localMemberScript(`
      member = User.find_by(id: ${Number(member.id)})
      if member && member.username.start_with?("svdex_test_") && member.email.end_with?("@example.invalid")
        ReviewableQueuedPost.where(target_created_by_id: member.id).destroy_all
        UserDestroyer.new(Discourse.system_user).destroy(member, { delete_posts: true, context: "SVDEX browser fixture" })
      end
    `);
  }
});

test("signed-in interest and offering actions open structured forms", async ({ page }, info) => {
  test.skip(info.project.name !== "desktop", "Native sign-in fixture runs once.");
  test.setTimeout(90_000);
  const output = localMemberScript(`
    ${nativeBrowserSession}
    public_offering = TopicCustomField.find_by!(name: "svdex_source_id", value: "svdex-ordinary-shares").topic
    private_offering = TopicCustomField.find_by!(name: "svdex_source_id", value: "svdex-private-seed-preferred").topic
    suffix = SecureRandom.hex(4)
    password = SecureRandom.hex(24)
    member = User.create!(username: "svdex_test_#{suffix}", email: "svdex_test_#{suffix}@example.invalid",
      password: password, active: true, approved: true, trust_level: 2)
    member.email_tokens.update_all(confirmed: true)
    Group.find_by!(name: SiteSetting.svdex_private_offerings_group_name).add(member)
    Chat::CategoryChannel.find_by!(name: "Lounge").add(member)
    puts JSON.generate(id: member.id, username: member.username, session: browser_session(member, password),
      public_offering_url: public_offering.relative_url, private_offering_url: private_offering.relative_url)
  `);
  const member = JSON.parse(output.trim().split("\n").at(-1));
  try {
    await useLocalSession(page, member.session);

    await visit(page, "/latest");
    const sidebar = page.locator("#d-sidebar");
    const accountLabels = ["Profile", "My posts", "Bookmarks", "Notifications", "Settings"];
    const personalLinks = /^(Profile|My posts|Bookmarks|Notifications|Settings)$/;
    const accountLinks = sidebar.getByRole("link", { name: personalLinks });
    const primaryNav = page.getByRole("navigation", { name: "Primary navigation" });
    await expect(accountLinks).toHaveText(["Bookmarks"]);
    await expect(sidebar.getByRole("link", { name: "My likes", exact: true })).toHaveCount(0);
    await visit(page, `/u/${member.username}/summary`);
    await expect(sidebar.getByRole("link", { name: "Profile", exact: true })).toHaveAttribute("href", `/u/${member.username}/summary`);
    await expect(sidebar.getByRole("link", { name: "Settings", exact: true })).toHaveAttribute("href", `/u/${member.username}/preferences`);
    await expect(sidebar.getByRole("link", { name: "Notifications", exact: true })).toHaveAttribute("href", `/u/${member.username}/notifications`);
    await expect(sidebar.getByRole("button", { name: "More", exact: true })).toHaveCount(0);
    await expect(sidebar.getByRole("link", { name: /^(Drafts|Review|Admin|Search chat|Start DM or group chat)$/ })).toHaveCount(0);
    await sidebar.getByRole("link", { name: "Profile", exact: true }).click();
    await expect(page).toHaveURL(url => url.pathname === `/u/${member.username}/summary`);
    await expect(accountLinks).toHaveText(accountLabels);
    for (const path of ["/company/svdex", "/fund/svdex-fund-i", "/person/daniel-park"]) {
      await visit(page, path);
      await expect(page.locator(".svdex-independent-company-header")).toBeVisible();
      await expect(accountLinks).toHaveText(accountLabels);
    }
    await primaryNav.getByRole("link", { name: "Companies", exact: true }).click();
    await page.getByRole("navigation", { name: "Companies views" }).getByRole("link", { name: "Offerings" }).click();
    await expect(page.getByRole("region", { name: "Listing filters" })).toBeVisible();
    const privateListing = page.getByRole("link", { name: "SVDEX — Seed Preferred", exact: true });
    await expect(privateListing).toBeVisible();
    await expect(page.getByRole("row").filter({ has: privateListing }).locator("td.svdex-offering-exemption")).toHaveText("506(b)");
    await privateListing.click();
    await expect(page.getByRole("heading", { name: "SVDEX — Seed Preferred", exact: true })).toBeVisible();
    await expect(page.locator(".svdex-security-detail-terms")).toContainText("506(b)");
    await expect(page.getByText("Offering details", { exact: true })).toHaveCount(0);
    await expect(page.getByRole("button", { name: "Post a bid", exact: true })).toHaveCount(0);
    await expect(accountLinks).toHaveCount(0);
    await expect(page.locator(".chat-header-icon a")).toHaveAttribute("href", "/chat/direct-messages");
    await visit(page, "/latest");
    await expect(accountLinks).toHaveCount(accountLabels.length);
    await page.getByRole("button", { name: "New post", exact: true }).click();
    await expect(page.locator("#reply-control")).toBeVisible();
    await expect(page.locator("#reply-control .category-chooser")).toContainText("Discussion");

    await visit(page, categoryPath("discussion"));
    await expect(page.locator(".chat-header-icon a")).toHaveAttribute("href", "/chat/direct-messages");
    await expect(page.locator(".chat-header-icon a")).toHaveAttribute("title", "Messages");
    const settings = page.locator(".d-header-icons").getByRole("link", { name: "Settings", exact: true });
    await expect(settings).toHaveAttribute("href", `/u/${member.username}/preferences`);
    await settings.hover();
    const [control, gear] = await Promise.all([settings.boundingBox(), settings.locator("svg").boundingBox()]);
    expect(gear.x + gear.width / 2).toBeCloseTo(control.x + control.width / 2, 0);
    expect(gear.y + gear.height / 2).toBeCloseTo(control.y + control.height / 2, 0);
    await settings.click();
    await expect(page).toHaveURL(url => url.pathname === `/u/${member.username}/preferences/account`);
    await visit(page, categoryPath("discussion"));
    await expect(accountLinks).toHaveCount(accountLabels.length);
    await sidebar.getByRole("link", { name: "Messages", exact: true }).click();
    await expect(page).toHaveURL(/\/chat\/direct-messages$/);
    const channels = page.getByRole("region", { name: "Channels", exact: true });
    const messages = page.getByRole("region", { name: "Messages", exact: true });
    const chatViews = page.getByRole("navigation", { name: "Chat views" });
    await expect(chatViews.getByRole("listitem")).toHaveText(["Messages", "Channels", "Find people"]);
    await expect(chatViews.getByRole("link", { name: "Messages", exact: true })).toHaveAttribute("aria-current", "page");
    await visit(page, "/chat/channels");
    await expect(channels.getByRole("link", { name: /Lounge/ })).toBeVisible();
    await expect(messages).toHaveCount(0);
    await expect(page.getByRole("navigation", { name: "Forums sections" })).toHaveCount(0);
    await channels.getByRole("link", { name: /Lounge/ }).click();
    await expect(page).toHaveURL(/\/chat\/c\/lounge\//);
    await visit(page, "/latest");
    await sidebar.getByRole("link", { name: "Messages", exact: true }).click();
    await expect(page).toHaveURL(/\/chat\/direct-messages$/);
    await expect(channels).toHaveCount(0);
    await expect(messages.getByRole("button", { name: "Start a conversation" })).toBeVisible();
    const scroll = messages.locator(".svdex-chat-panel__body");
    expect(await scroll.evaluate(panel => getComputedStyle(panel).overflowY)).toBe("auto");

    await visit(page, member.private_offering_url);
    await expect(page.getByRole("button", { name: "Express private interest", exact: true })).toHaveCount(0);
    await expect(page.locator("#reply-control")).toBeHidden();

    await visit(page, "/company-directory");
    await page.getByRole("button", { name: "Add company", exact: true }).click();
    const discovery = page.getByRole("dialog", { name: "Add company" });
    await expect(discovery.getByRole("button", { name: /my reports|review reports|request a profile|report a discovery/i })).toHaveCount(0);
    await expect(discovery.getByRole("searchbox")).toHaveCount(0);
    await discovery.getByLabel("Company name", { exact: true }).fill("Northstar Instruments");
    await discovery.getByLabel("Details").fill("Local browser check for an existing directory record.");
    await discovery.getByRole("button", { name: "Submit for review" }).click();
    await expect(discovery.getByText("Submitted for private review.")).toBeVisible();
    await expect(discovery.locator("code")).toHaveText(/^[a-f0-9-]{36}$/);
    await discovery.getByRole("button", { name: "Done", exact: true }).click();

    await visit(page, "/company-directory");
    await page.locator("#d-sidebar").getByRole("button", { name: "Post sell interest", exact: true }).click();
    const sell = page.getByRole("dialog", { name: "Place Ask", exact: true });
    const picker = sell.locator(".svdex-interest-company .select-kit-header");
    const terms = sell.getByLabel("Terms", { exact: true });
    await terms.fill("Existing draft terms for the selected company.");
    await picker.click();
    const companySearch = page.getByPlaceholder("Search by company name", { exact: true });
    await expect(page.getByRole("menuitemradio", { name: "SVDEX", exact: true })).toHaveCount(0);
    await companySearch.fill("No such company abc");
    await expect(page.locator(".svdex-interest-company .no-content")).toBeVisible();
    await companySearch.fill("SVDEX");
    await page.getByRole("menuitemradio", { name: "SVDEX", exact: true }).click();
    await expect(picker).toContainText("SVDEX");
    await expect(terms).toHaveValue("Existing draft terms for the selected company.");
    await expect(sell.getByRole("button", { name: "Post ask" })).toBeDisabled();

    const composer = page.locator("#reply-control");
    await visit(page, member.public_offering_url);
    await page.getByRole("button", { name: "Post public buy interest", exact: true }).click();
    await expect(composer.locator(".category-chooser")).toContainText("Buying & Selling");
    await expect(composer.locator(".mini-tag-chooser")).toContainText("buy-interest");
    await expect(composer.locator("#reply-title")).toHaveValue(/Buy interest in .*Ordinary Shares/);

    await visit(page, `${categoryPath("offerings")}/l/latest?svdex_view=directory`);
    await page.getByRole("button", { name: "Add security", exact: true }).click();
    const offeringForm = page.getByRole("dialog", { name: "Add security", exact: true });
    await expect(offeringForm.getByLabel("Offering name", { exact: true })).toBeVisible();
    await expect(offeringForm.getByRole("button", { name: /^(List an offering|Submit for review)$/ })).toHaveCount(0);
    await expect(page.locator("#reply-control")).toBeHidden();
    await expect(page).toHaveURL(/svdex_view=directory/);
    await offeringForm.getByRole("button", { name: "Cancel", exact: true }).click();


    const phone = await page.context().browser().newPage({
      storageState: await page.context().storageState(),
      viewport: { width: 375, height: 844 },
      isMobile: true,
      hasTouch: true,
    });
    try {
      const mobilePersonalLinks = /^(Profile|Bookmarks|Notifications)$/;
      const mobileAccountLabels = ["Profile", "Bookmarks", "Notifications"];
      await visit(phone, categoryPath("offerings"));
      const menu = phone.getByRole("button", { name: "Navigation menu", exact: true });
      const mobileSidebar = phone.locator(".sidebar-hamburger-dropdown");
      await menu.click();
      await expect(mobileSidebar.getByRole("link", { name: mobilePersonalLinks })).toHaveText(mobileAccountLabels);
      await mobileSidebar.getByRole("link", { name: "Profile", exact: true }).click();
      await expect(phone).toHaveURL(url => url.pathname === `/u/${member.username}/summary`);
      await phone.locator(".chat-header-icon a").click();
      await expect(phone).toHaveURL(/\/chat\/direct-messages$/);
      await expect(phone.getByRole("region", { name: "Messages", exact: true })).toBeVisible();
      await expect(phone.getByRole("region", { name: "Channels", exact: true })).toHaveCount(0);
      await fitsScreen(phone);

      await visit(phone, categoryPath("offerings"));
      await expect(phone.getByRole("button", { name: "Companies views: Offerings", exact: true })).toBeVisible();
      await expect(phone.getByRole("button", { name: "Post buy interest", exact: true })).toHaveCount(0);
    } finally {
      await phone.close();
    }
  } finally {
    localMemberScript(`
      member = User.find_by(id: ${Number(member.id)})
      if member && member.username.start_with?("svdex_test_") && member.email.end_with?("@example.invalid")
        DiscourseSvdex::DiscoveryReport.where(user: member).delete_all
        UserDestroyer.new(Discourse.system_user).destroy(member, { delete_posts: true, context: "SVDEX browser fixture" })
      end
    `);
  }
});

test("Accelerator applications are submitted privately to staff", async ({ page, request }, info) => {
  test.skip(info.project.name !== "desktop", "Submission and access control are verified once.");
  const member = JSON.parse(localMemberScript(`
    ${nativeBrowserSession}
    suffix = SecureRandom.hex(4)
    password = SecureRandom.hex(24)
    member = User.create!(username: "svdex_test_#{suffix}", email: "svdex_test_#{suffix}@example.invalid",
      password: password, active: true, approved: true, trust_level: 0)
    member.email_tokens.update_all(confirmed: true)
    puts JSON.generate(id: member.id, session: browser_session(member, password))
  `).trim().split("\n").at(-1));
  try {
    await visit(page, "/programs");
    await expect(page.getByRole("heading", { name: "Programs", exact: true })).toBeVisible();
    await expect(page.getByRole("link", { name: "Log in to apply", exact: true })).toHaveCount(0);
    await page.getByRole("link", { name: /^SVX Accelerator/ }).click();
    await expect(page).toHaveURL(/\/programs\/accelerator$/);
    await expect(page.getByRole("heading", { name: "SVX Accelerator", exact: true })).toBeVisible();
    await expect(page.getByRole("link", { name: "Log in to apply", exact: true })).toBeVisible();

    await useLocalSession(page, member.session);
    await visit(page, "/programs/accelerator");
    await page.getByLabel("Company", { exact: true }).fill("Cinder Instruments");
    await page.getByLabel("Website (optional)", { exact: true }).fill("https://cinder.example.invalid");
    await page.getByLabel("What are you building?", { exact: true }).fill("We build offline monitoring tools for industrial equipment.");
    await page.getByLabel("What would you like help with?", { exact: true }).fill("We would like help designing a repeatable pilot with manufacturers.");
    const submitted = page.waitForResponse(response => response.url().endsWith("/programs/accelerator/applications.json") && response.request().method() === "POST");
    await page.getByRole("button", { name: "Submit application", exact: true }).click();
    const response = await submitted;
    expect(response.status(), await response.text()).toBe(201);
    const { url } = await response.json();
    await expect(page.getByRole("link", { name: "View your application", exact: true })).toHaveAttribute("href", url);
    expect((await request.get(`${url}.json`)).status()).toBe(404);

    const id = Number(url.split("/").at(-1));
    const permissions = JSON.parse(localMemberScript(`
      topic = Topic.find(${id})
      puts JSON.generate(private: topic.private_message?, author: topic.user_id,
        staff: topic.allowed_groups.map(&:id), users: topic.allowed_users.map(&:id), expected_staff: Group::AUTO_GROUPS[:staff])
    `).trim().split("\n").at(-1));
    expect(permissions).toEqual({
      private: true, author: member.id, staff: [permissions.expected_staff], users: [member.id], expected_staff: permissions.expected_staff,
    });
  } finally {
    localMemberScript(`
      member = User.find_by(id: ${Number(member.id)})
      if member && member.username.start_with?("svdex_test_") && member.email.end_with?("@example.invalid")
        UserDestroyer.new(Discourse.system_user).destroy(member, { delete_posts: true, context: "SVDEX browser fixture" })
      end
    `);
  }
});

test("Companies owns My Listings and Events owns My Events", async ({ page }, info) => {
  test.skip(info.project.name !== "desktop", "The signed-in fixture covers both layouts.");
  test.setTimeout(75_000);
  const output = localMemberScript(`
    ${nativeBrowserSession}
    suffix = SecureRandom.hex(4)
    password = SecureRandom.hex(24)
    member = User.create!(username: "svdex_test_#{suffix}", email: "svdex_test_#{suffix}@example.invalid",
      password: password, active: true, approved: true, trust_level: 2)
    member.email_tokens.update_all(confirmed: true)
    other_title = "General discussion #{suffix}"
    PostCreator.create!(member, title: other_title, raw: "A general forum topic that does not express interest.",
      category: Category.find_by!(slug: "discussion").id, skip_validations: true, skip_jobs: true)
    title = "Buy interest in a company #{suffix}"
    PostCreator.create!(member, title: title, raw: "I would like to discuss buying an existing position in this company.",
      category: Category.find_by!(slug: "interest").id, tags: ["buy-interest"], skip_validations: true, skip_jobs: true)
    TopicQuery::DEFAULT_PER_PAGE_COUNT.times do |index|
      PostCreator.create!(member, title: "Bid for company #{index} #{suffix}", raw: "I'd like to discuss an existing position.",
        category: Category.find_by!(slug: "interest").id, tags: ["buy-interest"], skip_validations: true, skip_jobs: true, skip_rate_limits: true)
    end
    ask_title = "Sell interest in a company #{suffix}"
    PostCreator.create!(member, title: ask_title, raw: "I would like to discuss selling an existing position in this company.",
      category: Category.find_by!(slug: "interest").id, tags: ["sell-interest"], skip_validations: true, skip_jobs: true)
    offering_title = "Seed offering #{suffix}"
    PostCreator.create!(member, title: offering_title, raw: "Interests are available in the current financing round.",
      category: SiteSetting.svdex_public_offerings_category_id, tags: %w[506c], guardian: Discourse.system_user.guardian, skip_validations: true, skip_jobs: true)
    fund_title = "Fund offering #{suffix}"
    PostCreator.create!(member, title: fund_title, raw: "This fund is accepting commitments in its current financing round.",
      category: SiteSetting.svdex_public_offerings_category_id, tags: %w[506c svdex-fund-i], guardian: Discourse.system_user.guardian, skip_validations: true, skip_jobs: true)
    other_fund_title = "Industrial fund offering #{suffix}"
    PostCreator.create!(member, title: other_fund_title, raw: "This separate fund is accepting commitments in its financing round.",
      category: SiteSetting.svdex_public_offerings_category_id, tags: %w[506c breakwater-industrial-fund-i], guardian: Discourse.system_user.guardian, skip_validations: true, skip_jobs: true)
    older_offering_title = "Earlier offering #{suffix}"
    PostCreator.create!(member, title: older_offering_title, raw: "An earlier company offering to exercise the full list.",
      category: SiteSetting.svdex_public_offerings_category_id, tags: %w[506c], guardian: Discourse.system_user.guardian,
      skip_validations: true, skip_jobs: true, created_at: 1.week.ago)
    events_category = SiteSetting.svdex_events_category_id
    event_start = 3.days.from_now.utc.change(hour: 18, min: 0, sec: 0)
    past_event_start = event_start - 1.week
    event_title = "Founder financing roundtable #{suffix}"
    past_event_title = "Private market research office hours #{suffix}"
    [[event_title, event_start], [past_event_title, past_event_start]].each do |name, start|
      raw = <<~MD
        [event start="#{start.strftime('%Y-%m-%d %H:%M')}" timezone="UTC" status="public"]
        [/event]

        Bring questions and compare notes with other founders.
      MD
      PostCreator.create!(member, title: name, raw: raw, category: events_category, skip_rate_limits: true, skip_jobs: true)
    end
    discussion_title = "Event scheduling discussion #{suffix}"
    PostCreator.create!(member, title: discussion_title, raw: "A discussion about possible dates for a future event.",
      category: events_category, skip_validations: true, skip_jobs: true)
    attended = TopicCustomField.find_by!(name: "svdex_event_source", value: "svdex-community-qa").topic
    DiscourseEvents::Events::Invitee.create!(post_id: attended.first_post.id, user: member, status: DiscourseEvents::Events::Invitee.statuses[:going])
    restricted = TopicCustomField.find_by!(name: "svdex_source_id", value: "svdex-private-seed-preferred").topic
    company = User.find_by!(username: "svdex-company")
    require Rails.root.join("plugins/discourse-svdex/app/models/discourse_svdex/offering_bid").to_s
    DiscourseSvdex::OfferingBid.create!(user: member, topic: restricted, organization: company,
      amount_cents: 125025, currency: "USD", proposed_terms: "Private proposed price",
      confirmed_at: Time.current, expires_at: 30.days.from_now)
    DiscourseSvdex::InterestIndication.create!(user: member, organization: company, side: "buy", market: "either",
      amount_cents: 100000, currency: "USD", expires_at: 30.days.from_now)
    puts JSON.generate(id: member.id, username: member.username, session: browser_session(member, password), title: title,
      ask_title: ask_title, fund_title: fund_title, other_fund_title: other_fund_title, other_title: other_title, offering_title: offering_title,
      older_offering_title: older_offering_title,
      event_title: event_title, past_event_title: past_event_title, event_start: event_start.iso8601(3),
      discussion_title: discussion_title, attended_title: attended.title,
      can_invite: Guardian.new(member).can_invite_to_forum?)
  `);
  const member = JSON.parse(output.trim().split("\n").at(-1));
  try {
    await useLocalSession(page, member.session);
    const companiesTabs = page.getByRole("navigation", { name: "Companies views" });
    await visit(page, "/companies");
    const primary = page.getByRole("navigation", { name: "Primary navigation" });
    await expect(primary.getByRole("link")).toHaveText(["Companies", "Funds", "People", "Programs", "Events", "Updates"]);
    await expect(companiesTabs.getByRole("link")).toHaveText(["All", "Offerings", "My Listings"]);
    await companiesTabs.getByRole("link", { name: "My Listings", exact: true }).click();
    await expect(companiesTabs.getByRole("link", { name: "My Listings", exact: true })).toHaveAttribute("aria-current", "page");
    await expect(page.locator("#d-sidebar").getByRole("link", { name: "My Listings", exact: true })).toHaveCount(0);
    await expect(primary.getByRole("link", { name: "Companies", exact: true })).toHaveAttribute("aria-current", "page");
    const bids = page.getByRole("region", { name: "Published bids" });
    const asks = page.getByRole("region", { name: "Published asks" });
    const ownedOfferings = page.getByRole("region", { name: "Your offerings" });
    const moreBids = bids.getByRole("link", { name: "Show more", exact: true });
    await expect(page.getByRole("navigation", { name: "Listing type" })).toHaveCount(0);
    await expectDirectoryRecord(bids, moreBids);
    await expect(bids.locator(".svdex-owned-rows li")).toHaveCount(3);
    await expect(bids.getByRole("link", { name: member.title })).toHaveCount(0);
    await page.screenshot({ path: info.outputPath("my-listings-desktop.png") });
    await moreBids.click();
    await expect(page).toHaveURL(url => url.pathname === "/my-listings" && url.searchParams.get("section") === "bids");
    await expect(page.getByRole("heading", { name: "Bids", exact: true })).toBeVisible();
    await expect(companiesTabs.getByRole("link")).toHaveText(["All", "Offerings", "My Listings"]);
    await expect(bids.getByRole("link", { name: member.title })).toHaveCount(0);
    await bids.locator(".load-more-sentinel").scrollIntoViewIfNeeded();
    await expect(bids.getByRole("link", { name: member.title })).toBeVisible();
    await expect(bids.getByRole("link", { name: "Show more", exact: true })).toHaveCount(0);
    await expect(asks).toHaveCount(0);
    await expect(ownedOfferings).toHaveCount(0);
    await companiesTabs.getByRole("link", { name: "My Listings", exact: true }).click();
    await expect(page).toHaveURL(url => url.pathname === "/my-listings" && !url.searchParams.has("section"));
    await expectDirectoryRecord(bids, moreBids);
    await expect(bids.locator(".svdex-owned-rows li")).toHaveCount(3);
    await expectDirectoryRecord(asks, asks.getByRole("link", { name: member.ask_title }));
    await expectDirectoryRecord(ownedOfferings, ownedOfferings.getByRole("table").getByRole("link", { name: member.offering_title, exact: true }));
    await expect(page.getByText("Private proposed price")).toHaveCount(0);
    const moreOfferings = ownedOfferings.getByRole("link", { name: "Show more", exact: true });
    await expect(ownedOfferings.getByRole("link", { name: member.older_offering_title, exact: true })).toHaveCount(0);
    await moreOfferings.click();
    await expect(page).toHaveURL(url => url.searchParams.get("section") === "offerings");
    await expect(ownedOfferings.getByRole("link", { name: member.older_offering_title, exact: true })).toBeVisible();
    await expect(moreOfferings).toHaveCount(0);
    await expect(bids).toHaveCount(0);
    await expect(asks).toHaveCount(0);
    expect(await page.locator(".svdex-my-listings").evaluate(el => parseFloat(getComputedStyle(el).paddingBlockEnd))).toBeGreaterThanOrEqual(32);

    await primary.getByRole("link", { name: "Funds", exact: true }).click();
    const fundsTabs = page.getByRole("navigation", { name: "Funds views" });
    await expect(fundsTabs.getByRole("link")).toHaveText(["All", "Offerings", "My Listings"]);
    await fundsTabs.getByRole("link", { name: "Offerings", exact: true }).click();
    await expect(page).toHaveURL(url => url.searchParams.get("svdex_type") === "fund");
    await expect(page.getByRole("region", { name: "Applied listing filters" })).toHaveCount(0);
    await expect(page.getByRole("link", { name: member.fund_title, exact: true })).toBeVisible();
    await expect(page.getByRole("link", { name: member.other_fund_title, exact: true })).toBeVisible();
    await expect(page.getByRole("link", { name: member.offering_title })).toHaveCount(0);
    await fundsTabs.getByRole("link", { name: "My Listings", exact: true }).click();
    await expect(primary.getByRole("link", { name: "Funds", exact: true })).toHaveAttribute("aria-current", "page");
    await expect(page.getByRole("navigation", { name: "Listing type" })).toHaveCount(0);
    await expectDirectoryRecord(bids, moreBids);
    await expect(moreBids).toHaveAttribute("href", /[&?]svdex_type=fund(?:&|$)/);
    await expectDirectoryRecord(asks, asks.getByRole("link", { name: member.ask_title }));
    await expectDirectoryRecord(ownedOfferings, ownedOfferings.getByRole("link", { name: member.fund_title, exact: true }));
    await expect(ownedOfferings.getByRole("link", { name: member.other_fund_title, exact: true })).toBeVisible();
    await expect(ownedOfferings.getByRole("link", { name: member.offering_title, exact: true })).toBeVisible();

    const phone = await page.context().browser().newPage({
      baseURL: "http://localhost:4080", storageState: await page.context().storageState(),
      viewport: { width: 320, height: 760 }, isMobile: true, hasTouch: true,
    });
    try {
      await visit(phone, "/companies");
      await phone.getByRole("button", { name: "Companies views: All Companies", exact: true }).click();
      await phone.getByRole("list", { name: "Companies views" }).getByRole("link", { name: "My Listings", exact: true }).click();
      await expect(phone.getByRole("button", { name: "Companies views: My Listings", exact: true })).toBeVisible();
      await expect(phone.locator(".svdex-owned-view-menu")).toHaveCount(0);
      const phoneBids = phone.getByRole("region", { name: "Published bids" });
      const phoneAsks = phone.getByRole("region", { name: "Published asks" });
      const phoneOfferings = phone.getByRole("region", { name: "Your offerings" });
      const phoneMoreBids = phoneBids.getByRole("link", { name: "Show more", exact: true });
      await expectDirectoryRecord(phoneBids, phoneMoreBids);
      await expect(phoneBids.locator(".svdex-owned-rows li")).toHaveCount(3);
      await expectDirectoryRecord(phoneAsks, phoneAsks.getByRole("link", { name: member.ask_title }));
      await expectDirectoryRecord(phoneOfferings, phoneOfferings.getByRole("table"));
      await expect(phoneOfferings.getByRole("link", { name: "Show more", exact: true })).toHaveAttribute("href", /[?&]section=offerings/);
      await expect(phone.getByRole("button", { name: /^Close / })).toHaveCount(0);
      await phone.screenshot({ path: info.outputPath("my-listings-mobile.png") });
      await phoneMoreBids.click();
      await expect(phone).toHaveURL(url => url.searchParams.get("section") === "bids");
      await expect(phone.getByRole("heading", { name: "Bids", exact: true })).toBeVisible();
      await expect(phone.getByRole("button", { name: "Companies views: My Listings", exact: true })).toHaveCount(0);
      await expect(phoneAsks).toHaveCount(0);
      await phoneBids.locator(".load-more-sentinel").scrollIntoViewIfNeeded();
      await expect(phoneBids.getByRole("link", { name: member.title })).toBeVisible();
      await phone.goBack();
      await expect(phone.getByRole("button", { name: "Companies views: My Listings", exact: true })).toBeVisible();
      await visit(phone, "/my-listings?svdex_type=fund");
      await expect(phone.getByRole("button", { name: "Funds views: My Listings", exact: true })).toBeVisible();
      await expectDirectoryRecord(phoneBids, phoneMoreBids);
      await expect(phoneBids.locator(".svdex-owned-rows li")).toHaveCount(3);
      await expect(phone.locator(".svdex-owned-view-menu")).toHaveCount(0);
      await fitsScreen(phone);

      for (const screen of [page, phone]) {
        await visit(screen, categoryPath("events"));
        const navigation = screen.locator("#navigation-bar");
        if (screen === phone) await navigation.getByRole("button", { name: "Upcoming", exact: true }).click();
        const views = screen === phone ? screen.locator(".list-control-toggle-link-content:visible") : navigation;
        await expect(views.getByRole("link")).toHaveText(["Upcoming", "Past", "My Events"]);
        await views.getByRole("link", { name: "My Events", exact: true }).click();
        await expect(screen).toHaveURL(url => url.searchParams.get("svdex_view") === "mine");
        const events = screen.locator(".svdex-events-topics .topic-list-body");
        for (const name of [member.event_title, member.past_event_title, member.attended_title]) {
          await expect(events.locator("a.raw-topic-link", { hasText: name })).toBeVisible();
        }
        await expect(events.getByRole("link", { name: member.discussion_title, exact: true })).toHaveCount(0);
        await expect(events.getByRole("link", { name: "Founder Roundtable on Early Financing", exact: true })).toHaveCount(0);
        await fitsScreen(screen);
      }
    } finally {
      await phone.close();
    }
  } finally {
    localMemberScript(`
      member = User.find_by(id: ${Number(member.id)})
      if member && member.username.start_with?("svdex_test_") && member.email.end_with?("@example.invalid")
        require Rails.root.join("plugins/discourse-svdex/app/models/discourse_svdex/offering_bid").to_s
        DiscourseSvdex::OfferingBid.where(user: member).delete_all
        DiscourseSvdex::InterestIndication.where(user: member).delete_all
        UserDestroyer.new(Discourse.system_user).destroy(member, { delete_posts: true, context: "SVDEX browser fixture" })
      end
    `);
  }
});

test("Fund profile bids contribute to the fund directory", async ({ page, request }, info) => {
  test.skip(info.project.name !== "desktop", "One local member verifies publishing and aggregation.");
  const fixture = JSON.parse(localMemberScript(`
    ${nativeBrowserSession}
    suffix = SecureRandom.hex(4)
    password = SecureRandom.hex(24)
    member = User.create!(username: "svdex_test_#{suffix}", email: "svdex_test_#{suffix}@example.invalid",
      password: password, active: true, approved: true, trust_level: 2)
    member.email_tokens.update_all(confirmed: true)
    fund = DiscourseSvdex::Prototypes::CompanyProfileRecord.find_by!(kind: "funds", slug: "svdex-fund-i")
    puts JSON.generate(id: member.id, session: browser_session(member, password), fund_id: fund.id, suffix: suffix, path: fund.profile_url)
  `).trim().split("\n").at(-1));
  try {
    await useLocalSession(page, fixture.session);
    await visit(page, fixture.path);
    const bids = page.getByRole("region", { name: "Bids", exact: true });
    await expect(bids).toBeVisible();
    await expect(page.getByRole("region", { name: "Asks", exact: true })).toHaveCount(0);
    await bids.getByRole("button", { name: "Post bid", exact: true }).click();
    const form = page.getByRole("dialog", { name: "Place Bid", exact: true });
    await form.getByLabel("Title").fill(`Interest in a fund allocation ${fixture.suffix}`);
    await form.getByLabel("Amount (USD)", { exact: true }).fill("25000");
    await form.getByLabel("Terms", { exact: true }).fill("I would like to discuss available allocations to this fund.");
    const endpoint = `/listings/market-topics/profile-${fixture.fund_id}.json`;
    const submitted = page.waitForResponse(response => response.url().endsWith(endpoint) && response.request().method() === "POST");
    await form.getByRole("button", { name: "Post bid", exact: true }).click();
    const response = await submitted;
    expect(response.ok(), await response.text()).toBeTruthy();
    const topic = await response.json();
    await expect(bids.locator(`a[href="${topic.url}"]`)).toBeVisible();
    const boards = await (await request.get(endpoint)).json();
    expect(boards.boards.buy).toEqual(expect.arrayContaining([expect.objectContaining({ id: topic.id, amount_cents: 2500000 })]));
    expect(boards.boards.sell).toBeUndefined();
    await visit(page, "/fund-directory");
    const row = page.getByRole("row").filter({ has: page.getByRole("link", { name: "SVDEX Opportunity Fund I", exact: true }) });
    await expect(row.locator(".svdex-directory-fact--buy_interest a")).toContainText("$25K");
    await expect(row.locator(".svdex-directory-fact--activity time")).toBeVisible();
  } finally {
    localMemberScript(`
      member = User.find_by(id: ${fixture.id})
      if member&.username&.start_with?("svdex_test_") && member.email.end_with?("@example.invalid")
        UserDestroyer.new(Discourse.system_user).destroy(member, { delete_posts: true, context: "SVDEX browser fixture" })
      end
    `);
  }
});

test("Company boards aggregate public bids and asks and open native message drafts", async ({ page, request }, info) => {
  test.skip(info.project.name !== "desktop", "Public visibility, interest totals and native Chat are verified once.");
  test.setTimeout(100_000);
  const fixture = JSON.parse(localMemberScript(`
    ${nativeBrowserSession}
    ActiveRecord::Base.transaction do
      suffix = SecureRandom.hex(4)
      password = SecureRandom.hex(24)
      accounts = %w[author buyer outsider].map do |prefix|
        username = "mk_#{prefix}_#{suffix}"
        user = User.create!(username: username, email: "#{username}@example.invalid", password: password,
          active: true, approved: true, trust_level: 2)
        user.email_tokens.update_all(confirmed: true)
        user.user_option.update!(chat_enabled: true)
        user
      end
      company = DiscourseSvdex::Prototypes::CompanyProfileRecord.find_by!(kind: "companies", slug: "harborlight-energy")
      DiscourseSvdex::InterestVerification.record!(accounts.first, actor: User.find_by!(username: "svdex", admin: true),
        side: "buy", amount: "579321.01", checked_on: Date.current.iso8601, expires_on: (Date.current + 30).iso8601,
        evidence_reference: "Local browser badge fixture")
      sessions = accounts.first(2).map { |user| browser_session(user, password) }
      puts JSON.generate(suffix: suffix, sessions: sessions, ids: accounts.map(&:id),
        path: company.profile_url, target: "profile-#{company.id}")
    end
  `).trim().split("\n").at(-1));

  const endpoint = `/listings/market-topics/${fixture.target}`;
  const signIn = (screen, memberIndex) => useLocalSession(screen, fixture.sessions[memberIndex]);
  const publish = async (region, side, title, amount, formattedAmount) => {
    await page.getByRole("region", { name: region, exact: true }).getByRole("button", { name: `Post ${side.toLowerCase()}`, exact: true }).click();
    const form = page.getByRole("dialog", { name: `Place ${side}`, exact: true });
    await expect(form.getByText("This post and your username will be public. Any amount you enter goes into the company’s interest total.")).toBeVisible();
    await form.getByLabel("Title").fill(title);
    const security = form.getByLabel("Security (optional)");
    await expect(security).not.toHaveAttribute("required", "");
    await security.fill("Series C preferred");
    await form.getByLabel("Terms", { exact: true }).fill("I am interested in discussing preferred shares in an existing position.");
    const submit = form.getByRole("button", { name: `Post ${side.toLowerCase()}`, exact: true });
    await expect(submit).toBeDisabled();
    await form.getByLabel("Amount (USD)", { exact: true }).fill(amount);
    if (side === "Ask") {
      await expect(submit).toBeDisabled();
      const exemption = form.getByLabel("Exemption", { exact: true });
      await expect(exemption.locator('option[value="4a7"]')).toHaveAttribute("disabled", "");
      await exemption.selectOption("rule-144");
    } else {
      await expect(form.getByLabel("Exemption", { exact: true })).toHaveCount(0);
    }
    if (side === "Bid") {
      const share = form.getByRole("checkbox", { name: /Show a public .*verified badge/ });
      await expect(share).not.toBeChecked();
      await share.check();
    } else {
      await expect(form.getByRole("checkbox", { name: /verified badge/ })).toHaveCount(0);
    }
    const posted = page.waitForResponse(response => response.url().endsWith(`${endpoint}.json`) && response.request().method() === "POST");
    await form.getByRole("button", { name: `Post ${side.toLowerCase()}`, exact: true }).click();
    const response = await posted;
    expect(response.ok(), await response.text()).toBeTruthy();
    const topic = await response.json();
    expect(topic.url).toBeTruthy();
    const row = page.getByRole("region", { name: region, exact: true }).locator(".svdex-market-entry").filter({ has: page.locator(`a[href="${topic.url}"]`) });
    await expect(row.getByRole("link", { name: "Series C preferred", exact: true })).toBeVisible();
    const amountCell = row.locator(".svdex-market-amount");
    await expect(amountCell.getByTitle(formattedAmount, { exact: true })).toBeVisible();
    await expect(row.locator(".svdex-market-row-actions time")).toBeVisible();
    const close = row.getByRole("button", { name: `Close ${title}`, exact: true });
    const [closeBox, amountBox] = await Promise.all([close.boundingBox(), amountCell.getByTitle(formattedAmount, { exact: true }).boundingBox()]);
    expect(closeBox.x + closeBox.width).toBeCloseTo(amountBox.x + amountBox.width, 0);
    const [authorLine, actionLine] = await Promise.all([
      row.locator(".svdex-market-meta").first().boundingBox(), row.locator(".svdex-market-row-actions").boundingBox(),
    ]);
    expect(Math.abs(authorLine.y + authorLine.height - actionLine.y - actionLine.height)).toBeLessThan(3);
    if (side === "Bid") {
      const badge = row.getByTitle("Verified buying capacity", { exact: true });
      await expect(badge.getByText("$500K+", { exact: true })).toBeVisible();
      await expect(badge.locator(".d-icon-shield-halved")).toBeVisible();
    }
    return topic;
  };

  try {
    await signIn(page, 0);
    await visit(page, fixture.path);
    const bidTitle = `Bid for preferred shares ${fixture.suffix}`;
    const askTitle = `Ask for existing preferred shares ${fixture.suffix}`;
    const before = (await (await request.get(endpoint + ".json")).json()).published;
    const bid = await publish("Bids", "Bid", bidTitle, "250000–300000", "$250,000 to $300,000");
    // Respect Discourse's minimum interval between topics by the same member.
    await new Promise(resolve => setTimeout(resolve, 16_000));
    const ask = await publish("Asks", "Ask", askTitle, "125000", "$125,000");

    const guestBoards = await (await request.get(`${endpoint}.json`)).json();
    expect(guestBoards.boards.buy.find(topic => topic.id === bid.id)).toMatchObject({ security: "Series C preferred", amount_cents: 25_000_000, max_amount_cents: 30_000_000, verified_tier_usd: 500_000 });
    expect(guestBoards.boards.sell.find(topic => topic.id === ask.id)).toMatchObject({ security: "Series C preferred", amount_cents: 12_500_000 });
    expect((await request.get(`${ask.url}.json`)).ok()).toBeTruthy();
    expect(BigInt(guestBoards.published.buy_cents)).toBe(BigInt(before?.buy_cents ?? 0) + 25_000_000n);
    expect(BigInt(guestBoards.published.sell_cents)).toBe(BigInt(before?.sell_cents ?? 0) + 12_500_000n);
    expect(guestBoards.published.buy_minimum).toBe(true);

    const mobile = await page.context().browser().newPage({
      baseURL: "http://localhost:4080", storageState: await page.context().storageState(),
      viewport: { width: 320, height: 790 }, isMobile: true, hasTouch: true,
    });
    try {
      await visit(mobile, fixture.path);
      const board = mobile.locator(".svdex-company-market");
      const entry = board.locator(".svdex-market-entry").filter({ has: mobile.locator(`a[href="${bid.url}"]`) });
      const close = entry.getByRole("button", { name: `Close ${bidTitle}`, exact: true });
      await expectDirectoryRecord(board, close);
      const [authorLine, actionLine, closeBox, amountBox] = await Promise.all([
        entry.locator(".svdex-market-meta").first().boundingBox(), entry.locator(".svdex-market-row-actions").boundingBox(),
        close.boundingBox(), entry.locator(".svdex-market-amount").getByTitle("$250,000 to $300,000", { exact: true }).boundingBox(),
      ]);
      expect(Math.abs(authorLine.y + authorLine.height - actionLine.y - actionLine.height)).toBeLessThan(3);
      expect(closeBox.x + closeBox.width).toBeCloseTo(amountBox.x + amountBox.width, 0);
      await fitsScreen(mobile);
    } finally {
      await mobile.close();
    }

    const buyer = await page.context().browser().newPage({ baseURL: "http://localhost:4080" });
    try {
      await signIn(buyer, 1);
      await visit(buyer, fixture.path);
      await buyer.locator(`a.svdex-market-title[href="${ask.url}"]`).click();
      const contact = buyer.locator(".svdex-listing-contact");
      await expect(contact.getByRole("button", { name: "Message", exact: true })).toBeEnabled();
      await expect(contact.getByRole("button", { name: "Make Offer", exact: true })).toHaveCount(0);
      await expect(buyer.getByRole("button", { name: "Reply", exact: true }).first()).toBeVisible();
      await contact.getByRole("button", { name: "Message", exact: true }).click();
      await expect(buyer).toHaveURL(/\/chat\/c\//);
      const editor = buyer.locator("textarea.chat-composer__input");
      await expect(editor).toHaveValue(new RegExp("/t/-/" + ask.id));
      await expect(buyer.locator(".chat-message-container")).toHaveCount(0);
    } finally {
      await buyer.close();
    }

    await page.getByRole("button", { name: `Close ${bidTitle}`, exact: true }).click();
    await page.getByRole("dialog").getByRole("button", { name: "Yes", exact: true }).click();
    await expect(page.locator(`a.svdex-market-title[href="${bid.url}"]`)).toHaveCount(0);
    await expect.poll(async () => {
      const response = await request.get(endpoint + ".json");
      if (response.status() === 429) return null;
      expect(response.ok()).toBeTruthy();
      return BigInt((await response.json()).published?.buy_cents ?? 0);
    }).toBe(BigInt(before?.buy_cents ?? 0));
  } finally {
    localMemberScript(`
      User.where(id: ${JSON.stringify(fixture.ids)}).find_each do |member|
        UserDestroyer.new(Discourse.system_user).destroy(member, { delete_posts: true, context: "SVDEX market board browser fixture" })
      end
    `);
  }
});
