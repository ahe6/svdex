import { withoutPrefix } from "discourse/lib/get-url";

const modes = new Set(["latest", "top", "hot", "new", "unread", "unseen", "posted"]);

export function isTopicsFeedMode(mode) {
  return modes.has(mode);
}

export function isTopicsFeed(url) {
  const mode = withoutPrefix(url.pathname).replace(/^\/|\/$/g, "");
  return mode === "latest" || isTopicsFeedMode(mode) && ["1", "following"].includes(url.searchParams.get("svdex_topics"));
}
