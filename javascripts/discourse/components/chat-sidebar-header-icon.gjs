import Component from "@glimmer/component";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { and, not } from "discourse/truth-helpers";
import DButton from "discourse/ui-kit/d-button";
import dConcatClass from "discourse/ui-kit/helpers/d-concat-class";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";
import ChatHeaderIconUnreadIndicator from "discourse/plugins/chat/discourse/components/chat/header/icon/unread-indicator" with {
  discourseImport: "optional",
};
import { MODES } from "../services/chat-sidebar-panel";

export default class ChatSidebarHeaderIcon extends Component {
  @service chatSidebarPanel;
  @service chatStateManager;
  @service currentUser;
  @service router;
  @service site;

  get shouldControlSidebar() {
    return Boolean(
      this.chatSidebarPanel.canUseSidebar &&
        !this.chatSidebarPanel.isSuppressed &&
        this.chatSidebarPanel.mode === MODES.SIDEBAR &&
        !this.chatStateManager.isFullPageActive &&
        !this.chatStateManager.isDrawerActive
    );
  }

  get shouldOpenAnonDefaultChannel() {
    return Boolean(
      !this.currentUser &&
        !this.shouldControlSidebar &&
        !this.chatStateManager.isFullPageActive &&
        !this.chatStateManager.isDrawerActive
    );
  }

  get showUnreadIndicator() {
    return Boolean(this.currentUser && !this.currentUser.isInDoNotDisturb());
  }

  get isNativeActive() {
    return Boolean(
      this.args.isActive ||
        this.chatStateManager.isFullPageActive ||
        this.chatStateManager.isDrawerActive
    );
  }

  get nativeIcon() {
    return this.chatStateManager.isFullPageActive && this.site.desktopView
      ? "shuffle"
      : "d-chat";
  }

  get nativeTitle() {
    return this.chatStateManager.isFullPageActive && this.site.desktopView
      ? "chat.exit"
      : "chat.title_capitalized";
  }

  @action
  onToggleSidebar() {
    this.chatSidebarPanel.toggleSidebar();
  }

  @action
  async onOpenAnonDefaultChannel() {
    await this.chatSidebarPanel.ensureChannelsLoaded();
    const channel = this.chatSidebarPanel.activeChannel;
    if (channel?.routeModels) {
      this.router.transitionTo("chat.channel", ...channel.routeModels);
    } else {
      this.router.transitionTo("chat");
    }
  }

  @action
  onOpenNativeChat() {
    if (this.chatStateManager.isFullPageActive) {
      this.router.transitionTo(this.chatStateManager.lastKnownAppURL || "/");
      return;
    }

    if (this.chatStateManager.isDrawerPreferred) {
      this.chatStateManager.prefersDrawer();
    }

    this.router.transitionTo(
      this.chatStateManager.isDrawerActive
        ? "/chat"
        : this.chatStateManager.lastKnownChatURL || "/chat"
    );
  }

  <template>
    {{#if this.shouldControlSidebar}}
      <li class="header-dropdown-toggle chat-header-icon">
        <DButton
          aria-expanded={{if this.chatSidebarPanel.isVisible "true" "false"}}
          class={{dConcatClass
            "icon"
            "btn-flat"
            (if this.chatSidebarPanel.isVisible "active")
          }}
          tabindex="0"
          @action={{this.onToggleSidebar}}
          @translatedAriaLabel={{i18n
            (themePrefix "chat_sidebar.toggle_sidebar")
          }}
          @translatedTitle={{i18n (themePrefix "chat_sidebar.toggle_sidebar")}}
        >
          {{~dIcon "d-chat"~}}
          {{#if this.showUnreadIndicator}}
            <ChatHeaderIconUnreadIndicator
              @indicatorPreference={{@indicatorPreference}}
              @unreadCount={{@unreadCount}}
              @urgentCount={{@urgentCount}}
            />
          {{/if}}
        </DButton>
      </li>
    {{else if this.shouldOpenAnonDefaultChannel}}
      <li class="header-dropdown-toggle chat-header-icon">
        <DButton
          class="icon btn-flat"
          tabindex="0"
          @action={{this.onOpenAnonDefaultChannel}}
          @ariaLabel="chat.title_capitalized"
          @title="chat.title_capitalized"
        >
          {{~dIcon "d-chat"~}}
        </DButton>
      </li>
    {{else}}
      {{#unless (and this.site.mobileView this.isNativeActive)}}
        <li class="header-dropdown-toggle chat-header-icon">
          <DButton
            class={{dConcatClass
              "icon"
              "btn-flat"
              (if this.isNativeActive "active")
            }}
            tabindex="0"
            @action={{this.onOpenNativeChat}}
            @ariaLabel={{this.nativeTitle}}
            @title={{this.nativeTitle}}
          >
            {{~dIcon this.nativeIcon~}}
            {{#if
              (and
                this.showUnreadIndicator
                (not
                  (and
                    this.chatStateManager.isFullPageActive this.site.desktopView
                  )
                )
              )
            }}
              <ChatHeaderIconUnreadIndicator
                @indicatorPreference={{@indicatorPreference}}
                @unreadCount={{@unreadCount}}
                @urgentCount={{@urgentCount}}
              />
            {{/if}}
          </DButton>
        </li>
      {{/unless}}
    {{/if}}
  </template>
}
