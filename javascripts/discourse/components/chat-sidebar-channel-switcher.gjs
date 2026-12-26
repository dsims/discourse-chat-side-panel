import Component from "@glimmer/component";
import { fn } from "@ember/helper";
import { action } from "@ember/object";
import { service } from "@ember/service";
import DMenu from "discourse/float-kit/components/d-menu";
import { eq } from "discourse/truth-helpers";
import DButton from "discourse/ui-kit/d-button";
import DDropdownMenu from "discourse/ui-kit/d-dropdown-menu";
import dConcatClass from "discourse/ui-kit/helpers/d-concat-class";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";
import ChannelTitle from "discourse/plugins/chat/discourse/components/channel-title" with {
  discourseImport: "optional",
};
import ChatModalNewMessage from "discourse/plugins/chat/discourse/components/chat/modal/new-message" with {
  discourseImport: "optional",
};

export default class ChatSidebarChannelSwitcher extends Component {
  @service chat;
  @service chatSidebarPanel;
  @service currentUser;
  @service modal;

  get activeChannel() {
    return this.chatSidebarPanel.activeChannel;
  }

  get shouldShowDropdown() {
    return Boolean(
      this.activeChannel &&
        (this.chatSidebarPanel.hasMultipleChannels || this.currentUser)
    );
  }

  get hasBothSections() {
    return (
      this.chatSidebarPanel.publicChannels.length > 0 &&
      this.chatSidebarPanel.directMessageChannels.length > 0
    );
  }

  get canStartNewMessage() {
    return Boolean(this.chat?.userCanDirectMessage);
  }

  getChannelBadge(channel) {
    const tracking = channel?.tracking;
    if (!tracking) {
      return null;
    }

    const urgentCount = channel.isDirectMessageChannel
      ? (tracking.unreadCount || 0) +
        (tracking.mentionCount || 0) +
        (tracking.watchedThreadsUnreadCount || 0)
      : (tracking.mentionCount || 0) +
        (tracking.watchedThreadsUnreadCount || 0);

    if (urgentCount > 0) {
      return {
        isUrgent: true,
        label: urgentCount > 99 ? "99+" : String(urgentCount),
      };
    }

    if (
      (tracking.unreadCount || 0) + (channel.unreadThreadsCountSinceLastViewed || 0) >
      0
    ) {
      return { isUrgent: false, label: null };
    }

    return null;
  }

  @action
  pickChannel(channel, closeMenu) {
    this.chatSidebarPanel.selectChannel(channel);
    closeMenu?.();
  }

  @action
  openChannelSettings(closeMenu) {
    closeMenu?.();
    const channel = this.activeChannel;
    if (!channel?.routeModels) {
      return;
    }

    const route =
      channel.isOpen && channel.currentUserMembership?.following
        ? "chat.channel.info.preferences"
        : "chat.channel.info.settings";

    this.chatSidebarPanel.openFullPageRoute(route, ...channel.routeModels);
  }

  @action
  browseChannels(closeMenu) {
    closeMenu?.();
    this.chatSidebarPanel.openFullPageRoute("chat.browse.open");
  }

  @action
  openNewMessage(closeMenu) {
    closeMenu?.();
    this.modal.show(ChatModalNewMessage);
  }

  <template>
    {{#if this.shouldShowDropdown}}
      <DMenu
        @contentRole="menu"
        @identifier="chat-sidebar-channel-switcher"
        @title={{i18n (themePrefix "chat_sidebar.switch_channel")}}
        @triggerClass="btn-transparent chat-sidebar-panel__channel-trigger"
      >
        <:trigger>
          <ChannelTitle @channel={{this.activeChannel}} />
          {{dIcon "angle-down" class="chat-sidebar-panel__channel-caret"}}
        </:trigger>
        <:content as |menu|>
          <DDropdownMenu as |dropdown|>
            {{#if this.chatSidebarPanel.publicChannels.length}}
              <dropdown.subheader role="presentation">
                {{i18n "chat.browse.title"}}
              </dropdown.subheader>
              {{#each this.chatSidebarPanel.publicChannels as |channel|}}
                <dropdown.item role="none">
                  <DButton
                    class={{dConcatClass
                      "chat-sidebar-panel__channel-item"
                      (if (eq channel.id this.activeChannel.id) "--active")
                    }}
                    role="menuitem"
                    @action={{fn this.pickChannel channel menu.close}}
                  >
                    <ChannelTitle @channel={{channel}} />
                    {{#let (this.getChannelBadge channel) as |badge|}}
                      {{#if badge}}
                        <div
                          class={{dConcatClass
                            "c-unread-indicator chat-channel-unread-indicator"
                            (if badge.isUrgent "-urgent" "d-new-indicator")
                          }}
                        >
                          <div
                            class="c-unread-indicator__number chat-channel-unread-indicator__number"
                          >
                            {{#if badge.isUrgent}}{{badge.label}}{{else}}&nbsp;{{/if}}
                          </div>
                        </div>
                      {{/if}}
                    {{/let}}
                  </DButton>
                </dropdown.item>
              {{/each}}
            {{/if}}

            {{#if this.hasBothSections}}
              <dropdown.divider role="none" />
            {{/if}}

            {{#if this.chatSidebarPanel.directMessageChannels.length}}
              <dropdown.subheader role="presentation">
                {{i18n "chat.direct_messages.title"}}
              </dropdown.subheader>
              {{#each
                this.chatSidebarPanel.directMessageChannels
                as |channel|
              }}
                <dropdown.item role="none">
                  <DButton
                    class={{dConcatClass
                      "chat-sidebar-panel__channel-item"
                      (if (eq channel.id this.activeChannel.id) "--active")
                    }}
                    role="menuitem"
                    @action={{fn this.pickChannel channel menu.close}}
                  >
                    <ChannelTitle @channel={{channel}} />
                    {{#let (this.getChannelBadge channel) as |badge|}}
                      {{#if badge}}
                        <div
                          class={{dConcatClass
                            "c-unread-indicator chat-channel-unread-indicator"
                            (if badge.isUrgent "-urgent" "d-new-indicator")
                          }}
                        >
                          <div
                            class="c-unread-indicator__number chat-channel-unread-indicator__number"
                          >
                            {{#if badge.isUrgent}}{{badge.label}}{{else}}&nbsp;{{/if}}
                          </div>
                        </div>
                      {{/if}}
                    {{/let}}
                  </DButton>
                </dropdown.item>
              {{/each}}
            {{/if}}

            <dropdown.divider role="none" />

            {{#if this.currentUser}}
              <dropdown.item role="none">
                <DButton
                  role="menuitem"
                  @action={{fn this.openChannelSettings menu.close}}
                  @icon="gear"
                  @label="chat.channel_settings.title"
                />
              </dropdown.item>
            {{/if}}

            <dropdown.item role="none">
              <DButton
                role="menuitem"
                @action={{fn this.browseChannels menu.close}}
                @icon="magnifying-glass"
                @label="chat.channels_list_popup.browse"
              />
            </dropdown.item>

            {{#if this.canStartNewMessage}}
              <dropdown.item role="none">
                <DButton
                  role="menuitem"
                  @action={{fn this.openNewMessage menu.close}}
                  @icon="plus"
                  @label="chat.direct_messages.new"
                />
              </dropdown.item>
            {{/if}}
          </DDropdownMenu>
        </:content>
      </DMenu>
    {{else if this.activeChannel}}
      <div class="chat-sidebar-panel__channel-trigger">
        <ChannelTitle @channel={{this.activeChannel}} />
      </div>
    {{else}}
      <span class="chat-sidebar-panel__channel-title --static">
        {{i18n "chat.title_capitalized"}}
      </span>
    {{/if}}
  </template>
}
