import { wantsNewWindow } from "discourse/lib/intercept-click";
import DiscourseURL from "discourse/lib/url";

function canOpenProfileRow(event) {
  return !wantsNewWindow(event) && !event.altKey && window.getSelection()?.type !== "Range" &&
    !event.target.closest("a, button, input, select, textarea, label, summary, [role='button'], [role='menuitem']");
}

export default function openProfileRow(url, event) {
  if (canOpenProfileRow(event)) DiscourseURL.routeTo(url);
}
