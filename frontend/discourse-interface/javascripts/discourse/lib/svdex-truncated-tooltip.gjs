import { registerDestructor } from "@ember/destroyable";
import { service } from "@ember/service";
import Modifier from "ember-modifier";

let tooltipSequence = 0;

export default class TruncatedTooltip extends Modifier {
  @service tooltip;
  cleanup;

  constructor(owner, args) {
    super(owner, args);
    registerDestructor(this, () => this.cleanup?.());
  }

  modify(element, [text], { fallback }) {
    this.cleanup?.();
    const identifier = `svdex-truncated-${++tooltipSequence}`;
    let open = false;
    const show = event => {
      if (open || event.pointerType === "touch") return;
      const clipped = element.scrollWidth > element.clientWidth || element.scrollHeight > element.clientHeight;
      const content = clipped ? text : fallback;
      if (!content) return;

      open = true;
      this.tooltip.show(element, { identifier, content, ariaLabel: content, animated: false });
    };
    const close = () => {
      if (!open) return;
      open = false;
      this.tooltip.close(identifier);
    };

    element.addEventListener("pointerenter", show);
    element.addEventListener("focusin", show);
    element.addEventListener("pointerleave", close);
    element.addEventListener("focusout", close);
    this.cleanup = () => {
      element.removeEventListener("pointerenter", show);
      element.removeEventListener("focusin", show);
      element.removeEventListener("pointerleave", close);
      element.removeEventListener("focusout", close);
      close();
    };
  }
}
