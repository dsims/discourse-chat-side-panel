import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import Service, { service } from "@ember/service";
import KeyValueStore from "discourse/lib/key-value-store";
import optionalService from "discourse/lib/optional-service";

const STORE_NAMESPACE = "chat_sidebar_panel_";
const MODE_KEY = "mode";
const OPEN_KEY = "open";
const WIDTH_KEY = "width";
const CHANNEL_ID_KEY = "channel_id";

const EXCLUDED_ROUTE_PREFIXES = ["live-room", "topic-zoom"];

export const MODES = {
  SIDEBAR: "sidebar",
  DRAWER: "drawer",
  FULL_PAGE: "full-page",
};

export default class ChatSidebarPanelService extends Service {
  @service appEvents;
  @service chat;
  @service chatChannelsManager;
  @service chatStateManager;
  @service currentUser;
  @service router;
  @service site;
  @service siteSettings;
  @optionalService embeddableChat;

  @tracked mode = MODES.SIDEBAR;
  @tracked isOpen = true;
  @tracked width = 360;
  @tracked selectedChannelId = null;
  @tracked viewportWideEnough = false;
  @tracked isResizing = false;
  @tracked loadingChannels = false;
  @tracked activeThread = null;
  @tracked targetMessageId = null;
  @tracked loadingThread = false;
  @tracked isAboveComposer = false;

  _store = new KeyValueStore(STORE_NAMESPACE);
  _mediaQuery = null;
  _navigatingToFullPage = false;
  _composerCheckRaf = null;
  _appliedWidth = null;
  _lastVisible = null;

  constructor() {
    super(...arguments);
    this.#loadPreferences();
    this.#setupMediaQuery();
    this.router.on("routeWillChange", this._onRouteWillChange);
    this.appEvents.on("composer:opened", this, this.checkComposerOverlap);
    this.appEvents.on("composer:closed", this, this.checkComposerOverlap);
    this.appEvents.on("composer:resized", this, this.checkComposerOverlap);
    window.addEventListener("resize", this.checkComposerOverlap, {
      passive: true,
    });
  }

  willDestroy() {
    super.willDestroy(...arguments);
    this.router.off("routeWillChange", this._onRouteWillChange);
    this.appEvents.off("composer:opened", this, this.checkComposerOverlap);
    this.appEvents.off("composer:closed", this, this.checkComposerOverlap);
    this.appEvents.off("composer:resized", this, this.checkComposerOverlap);
    window.removeEventListener("resize", this.checkComposerOverlap);
    if (this._composerCheckRaf) {
      cancelAnimationFrame(this._composerCheckRaf);
      this._composerCheckRaf = null;
    }
    this._mediaQuery?.removeEventListener("change", this._onMediaChange);
    document.body.classList.remove("chat-sidebar-panel-open");
    document.body.classList.remove("chat-sidebar-panel-resizing");
    document.documentElement.style.removeProperty("--chat-sidebar-panel-width");
  }

  #loadPreferences() {
    const savedMode = this._store.get(MODE_KEY);
    if (Object.values(MODES).includes(savedMode)) {
      this.mode = savedMode;
    } else {
      this.mode = MODES.SIDEBAR;
    }

    const savedOpen = this._store.getObject(OPEN_KEY);
    if (typeof savedOpen === "boolean") {
      this.isOpen = savedOpen;
    } else {
      this.isOpen = this.currentUser
        ? Boolean(settings.default_open)
        : Boolean(settings.default_open_for_anon);
    }

    const savedWidth = parseInt(this._store.get(WIDTH_KEY), 10);
    const defaultWidth = Number(settings.default_width) || 360;
    this.width = this.clampWidth(
      Number.isFinite(savedWidth) ? savedWidth : defaultWidth
    );

    const savedChannelId = parseInt(this._store.get(CHANNEL_ID_KEY), 10);
    if (Number.isFinite(savedChannelId) && savedChannelId > 0) {
      this.selectedChannelId = savedChannelId;
    }

    this.applyWidthCssVar();
  }

  #setupMediaQuery() {
    const minViewport = Number(settings.min_viewport_width) || 1200;
    this._mediaQuery = window.matchMedia(`(min-width: ${minViewport}px)`);
    this.viewportWideEnough = this._mediaQuery.matches;
    this._mediaQuery.addEventListener("change", this._onMediaChange);
  }

  @action
  _onMediaChange(event) {
    this.viewportWideEnough = event.matches;
    this.syncBodyState();
  }

  @action
  _onRouteWillChange(transition) {
    if (
      !this.canUseSidebar ||
      this.mode !== MODES.SIDEBAR ||
      this.isSuppressed ||
      this._navigatingToFullPage ||
      this.chatStateManager.isFullPageActive ||
      this.chatStateManager.isDrawerActive ||
      !transition?.from
    ) {
      return;
    }

    const targetName = transition?.to?.name;
    if (!targetName) {
      return;
    }

    const params = this.#collectRouteParams(transition.to);
    const channelId =
      parseInt(params.channelId, 10) || this.activeChannel?.id || null;

    if (targetName === "chat.channel" || targetName === "chat.channel.index") {
      if (!Number.isFinite(channelId)) {
        return;
      }
      transition.abort();
      this.openChannel(channelId);
      return;
    }

    if (!this.isVisible) {
      return;
    }

    if (
      targetName === "chat.channel.thread" ||
      targetName.startsWith("chat.channel.thread.")
    ) {
      const threadId = parseInt(params.threadId, 10);
      if (!Number.isFinite(threadId)) {
        return;
      }
      const messageId = params.messageId
        ? parseInt(params.messageId, 10)
        : null;
      transition.abort();
      this.openThread(channelId, threadId, messageId);
      return;
    }

    if (
      targetName === "chat.channel.pins" ||
      targetName === "chat.channel.threads"
    ) {
      transition.abort();
      this.openInFullPageTemporarily(targetName, channelId);
      return;
    }

    if (targetName === "chat.channel.near-message") {
      const messageId = params.messageId
        ? parseInt(params.messageId, 10)
        : null;
      if (!Number.isFinite(messageId)) {
        return;
      }
      transition.abort();
      this.jumpToMessage(channelId, messageId);
    }
  }

  #collectRouteParams(routeInfo) {
    const merged = {};
    let current = routeInfo;
    while (current) {
      if (current.params) {
        Object.assign(merged, current.params);
      }
      current = current.parent;
    }
    return merged;
  }

  get minWidth() {
    return Number(settings.min_width) || 280;
  }

  get maxWidth() {
    return Number(settings.max_width) || 600;
  }

  get allowResize() {
    return Boolean(settings.allow_resize);
  }

  get canUseChat() {
    return Boolean(
      this.siteSettings.chat_enabled &&
        (this.chat?.userCanChat || this.chat?.anonymousUserCanViewPublicChat)
    );
  }

  get canUseSidebar() {
    return Boolean(
      this.site.desktopView && this.canUseChat && this.viewportWideEnough
    );
  }

  get isExcludedRoute() {
    const routeName = this.router.currentRouteName;
    if (!routeName) {
      return false;
    }
    return EXCLUDED_ROUTE_PREFIXES.some(
      (prefix) => routeName === prefix || routeName.startsWith(`${prefix}.`) || routeName.startsWith(`${prefix}-`)
    );
  }

  get isSuppressed() {
    return Boolean(
      this.isExcludedRoute || this.embeddableChat?.isChatDocked
    );
  }

  get isVisible() {
    return Boolean(
      this.canUseSidebar &&
        this.mode === MODES.SIDEBAR &&
        this.isOpen &&
        this.chatStateManager.canInteract &&
        !this.isSuppressed &&
        !this.chatStateManager.isFullPageActive &&
        !this.chatStateManager.isDrawerActive
    );
  }

  get publicChannels() {
    return this.chatChannelsManager.publicMessageChannels || [];
  }

  get directMessageChannels() {
    return this.chatChannelsManager.directMessageChannels || [];
  }

  get availableChannels() {
    return [...this.publicChannels, ...this.directMessageChannels];
  }

  get hasMultipleChannels() {
    return this.availableChannels.length > 1;
  }

  get activeChannel() {
    const channels = this.availableChannels;
    if (!channels.length) {
      return null;
    }

    if (this.selectedChannelId) {
      const saved = channels.find((c) => c.id === this.selectedChannelId);
      if (saved) {
        return saved;
      }
    }

    const lastChannelId = Number(
      this.currentUser?.custom_fields?.last_chat_channel_id
    );
    if (lastChannelId > 0) {
      const lastVisited = channels.find((c) => c.id === lastChannelId);
      if (lastVisited) {
        return lastVisited;
      }
    }

    const defaultId = Number(settings.default_channel_id) || 0;
    if (defaultId > 0) {
      const configured = channels.find((c) => c.id === defaultId);
      if (configured) {
        return configured;
      }
    }

    return this.publicChannels[0] || this.directMessageChannels[0] || null;
  }

  clampWidth(value) {
    const maxAllowed = Math.min(
      this.maxWidth,
      Math.max(this.minWidth, Math.floor(window.innerWidth * 0.5))
    );
    return Math.max(this.minWidth, Math.min(maxAllowed, Math.round(value)));
  }

  applyWidthCssVar() {
    const value = `${this.width}px`;
    if (this._appliedWidth === value) {
      return;
    }
    this._appliedWidth = value;
    document.documentElement.style.setProperty(
      "--chat-sidebar-panel-width",
      value
    );
  }

  syncBodyState() {
    const visible = this.isVisible;
    document.body.classList.toggle("chat-sidebar-panel-open", visible);
    document.body.classList.toggle(
      "chat-sidebar-panel-resizing",
      this.isResizing
    );
    this.applyWidthCssVar();

    if (visible !== this._lastVisible) {
      this._lastVisible = visible;
      this.checkComposerOverlap();
    }
  }

  @action
  checkComposerOverlap() {
    if (this._composerCheckRaf) {
      return;
    }

    this._composerCheckRaf = requestAnimationFrame(() => {
      this._composerCheckRaf = null;

      if (this.isDestroying || !this.isVisible) {
        this.isAboveComposer = false;
        return;
      }

      const composer = document.getElementById("reply-control");
      if (
        !composer ||
        composer.classList.contains("closed") ||
        document.body.classList.contains("peek-mode-active")
      ) {
        this.isAboveComposer = false;
        return;
      }

      const spaceToRight =
        document.documentElement.clientWidth -
        composer.offsetLeft -
        composer.offsetWidth;

      this.isAboveComposer = spaceToRight < this.width;
    });
  }

  @action
  async ensureChannelsLoaded() {
    if (!this.canUseChat) {
      return;
    }

    if (this.availableChannels.length > 0) {
      return;
    }

    this.loadingChannels = true;
    try {
      await this.chat.loadChannels();
      const defaultId = Number(settings.default_channel_id) || 0;
      if (
        defaultId > 0 &&
        !this.availableChannels.some((c) => c.id === defaultId)
      ) {
        await this.chatChannelsManager.find(defaultId).catch(() => null);
      }
    } finally {
      this.loadingChannels = false;
    }
  }

  @action
  setMode(mode) {
    this.mode = mode;
    this._store.set({ key: MODE_KEY, value: mode });
    this.syncBodyState();
  }

  @action
  setOpen(open) {
    this.isOpen = Boolean(open);
    this._store.setObject({ key: OPEN_KEY, value: this.isOpen });
    this.syncBodyState();
  }

  @action
  setWidth(width, { persist = true } = {}) {
    this.width = this.clampWidth(width);
    this.applyWidthCssVar();
    this.checkComposerOverlap();
    if (persist) {
      this._store.set({ key: WIDTH_KEY, value: String(this.width) });
    }
  }

  @action
  setResizing(resizing) {
    this.isResizing = Boolean(resizing);
    this.syncBodyState();
  }

  @action
  selectChannel(channel) {
    if (!channel?.id) {
      return;
    }
    this.activeThread = null;
    this.targetMessageId = null;
    this.selectedChannelId = channel.id;
    this._store.set({ key: CHANNEL_ID_KEY, value: String(channel.id) });
  }

  async #resolveChannel(channelId) {
    let channel =
      this.availableChannels.find((c) => c.id === channelId) ||
      this.activeChannel;

    if (!channel && channelId) {
      channel = await this.chatChannelsManager
        .find(channelId)
        .catch(() => null);
    }

    if (channel && this.selectedChannelId !== channel.id) {
      this.selectedChannelId = channel.id;
      this._store.set({ key: CHANNEL_ID_KEY, value: String(channel.id) });
    }

    return channel;
  }

  @action
  async openChannel(channelId) {
    this.activeThread = null;
    this.targetMessageId = null;

    if (!this.isOpen) {
      this.setOpen(true);
    }

    await this.#resolveChannel(channelId);
  }

  @action
  async openThread(channelId, threadId, messageId = null) {
    this.loadingThread = true;
    this.targetMessageId = messageId;

    try {
      const channel = await this.#resolveChannel(channelId);
      if (!channel) {
        this.closeThread();
        return;
      }

      const thread = await channel.threadsManager.find(channel.id, threadId);
      if (thread) {
        channel.activeThread = thread;
        this.activeThread = thread;
      } else {
        this.closeThread();
      }
    } finally {
      this.loadingThread = false;
    }
  }

  @action
  async jumpToMessage(channelId, messageId) {
    await this.#resolveChannel(channelId);
    this.activeThread = null;
    this.targetMessageId = messageId;
  }

  @action
  closeThread() {
    if (this.activeChannel) {
      this.activeChannel.activeThread = null;
    }
    this.activeThread = null;
    this.targetMessageId = null;
  }

  @action
  toggleSidebar() {
    if (!this.canUseSidebar) {
      return;
    }

    if (this.isVisible) {
      this.setOpen(false);
    } else {
      this.setMode(MODES.SIDEBAR);
      this.setOpen(true);
      this.ensureChannelsLoaded();
    }
  }

  @action
  closeSidebar() {
    this.setOpen(false);
  }

  @action
  dockToSidebar(channel = null, thread = null) {
    if (!this.canUseSidebar) {
      return;
    }

    if (channel?.id) {
      this.selectChannel(channel);
    }

    if (thread) {
      if (channel) {
        channel.activeThread = thread;
      }
      this.activeThread = thread;
      this.targetMessageId = null;
    }

    const wasFullPage = this.chatStateManager.isFullPageActive;
    const wasDrawer = this.chatStateManager.isDrawerActive;

    this.setMode(MODES.SIDEBAR);
    this.setOpen(true);

    if (wasDrawer) {
      this.appEvents.trigger("chat:toggle-close");
    }

    if (wasFullPage) {
      this.chatStateManager.prefersDrawer();
      this.router.transitionTo(this.chatStateManager.lastKnownAppURL || "/");
    }

    this.ensureChannelsLoaded();
  }

  @action
  switchToDrawer() {
    const channel = this.activeChannel;
    const thread = this.activeThread;
    this.closeThread();
    this.setMode(MODES.DRAWER);
    this.setOpen(false);
    this.chatStateManager.prefersDrawer();

    let url = "/chat";
    if (channel && thread) {
      url = `/chat/c/${channel.slug || "-"}/${channel.id}/t/${thread.id}`;
    } else if (channel) {
      url = `/chat/c/${channel.slug || "-"}/${channel.id}`;
    }

    this.chatStateManager.storeChatURL?.(url);
    this.appEvents.trigger("chat:open-url", url);
  }

  @action
  switchToFullPage() {
    const channel = this.activeChannel;
    const thread = this.activeThread;
    this.closeThread();
    this._navigatingToFullPage = true;
    this.setMode(MODES.FULL_PAGE);
    this.setOpen(false);
    this.chatStateManager.storeAppURL();
    this.chatStateManager.prefersFullPage();

    try {
      if (thread?.routeModels) {
        this.router.transitionTo("chat.channel.thread", ...thread.routeModels);
      } else if (channel?.routeModels) {
        this.router.transitionTo("chat.channel", ...channel.routeModels);
      } else {
        this.router.transitionTo("chat");
      }
    } finally {
      this._navigatingToFullPage = false;
    }
  }

  @action
  async openInFullPageTemporarily(routeName, channelId) {
    const channel = await this.#resolveChannel(channelId);
    if (!channel?.routeModels) {
      return;
    }

    this._navigatingToFullPage = true;
    this.chatStateManager.storeAppURL();
    this.chatStateManager.prefersFullPage();

    try {
      this.router.transitionTo(routeName, ...channel.routeModels);
    } finally {
      this._navigatingToFullPage = false;
    }
  }

  @action
  openFullPageRoute(routeName, ...models) {
    this.closeThread();
    this._navigatingToFullPage = true;
    this.setMode(MODES.FULL_PAGE);
    this.setOpen(false);
    this.chatStateManager.storeAppURL();
    this.chatStateManager.prefersFullPage();

    try {
      this.router.transitionTo(routeName, ...models);
    } finally {
      this._navigatingToFullPage = false;
    }
  }
}
