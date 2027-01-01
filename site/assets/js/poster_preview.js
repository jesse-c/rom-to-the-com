// One listener per table, including rows replaced by LiveView searches.
export default {
  mounted() {
    const controller = new AbortController();
    const options = { signal: controller.signal };
    let timer;
    let current;

    const close = () => {
      clearTimeout(timer);
      current?.removeAttribute("data-preview-open");
      current = null;
    };

    const show = (button, interaction) => {
      close();
      current = button;
      button.setAttribute("data-preview-open", "");
      const record = () => {
        if (button.isConnected && !document.hidden) {
          this.pushEvent("poster-preview", { id: button.dataset.filmId, interaction });
        }
      };
      if (interaction === "hover") timer = setTimeout(record, 750);
      else record();
    };

    this.el.addEventListener("pointerover", (event) => {
      const button = event.target.closest("[data-film-id]");
      if (event.pointerType === "mouse" && button && button !== current) {
        show(button, "hover");
      }
    }, options);

    this.el.addEventListener("pointerout", (event) => {
      if (event.pointerType === "mouse" && current === event.target) close();
    }, options);

    this.el.addEventListener("click", (event) => {
      const button = event.target.closest("[data-film-id]");
      if (!button || event.pointerType === "mouse") return;
      if (current === button) close();
      else show(button, event.detail === 0 ? "keyboard" : "tap");
    }, options);

    document.addEventListener("pointerdown", (event) => {
      if (current && !current.contains(event.target)) close();
    }, options);
    document.addEventListener("keydown", (event) => {
      if (event.key === "Escape") close();
    }, options);
    document.addEventListener("visibilitychange", close, options);
    this.cleanup = () => {
      close();
      controller.abort();
    };
  },

  destroyed() {
    this.cleanup();
  },
};
