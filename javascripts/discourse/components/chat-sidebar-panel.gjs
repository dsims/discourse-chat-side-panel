import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { array } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { modifier } from "ember-modifier";
import { and, not } from "discourse/truth-helpers";
import DButton from "discourse/ui-kit/d-button";
import DEmptyState from "discourse/ui-kit/d-empty-state";
import dConcatClass from "discourse/ui-kit/helpers/d-concat-class";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";
import ChatNavbar from "discourse/plugins/chat/discourse/components/chat/navbar" with {
  discourseImport: "optional",
};
import ChatChannel from "discourse/plugins/chat/discourse/components/chat-channel" with {
  discourseImport: "optional",
};
import ChatSkeleton from "discourse/plugins/chat/discourse/components/chat-skeleton" with {
  discourseImport: "optional",
};
import ChatThread from "discourse/plugins/chat/discourse/components/chat-thread" with {
  discourseImport: "optional",
};
import ChatSidebarChannelSwitcher from "./chat-sidebar-channel-switcher";

const KEYBOARD_RESIZE_STEP = 20;

export default class ChatSidebarPanel extends Component {
  @service chatSidebarPanel;
  @service currentUser;
  @service router;
  @service siteSettings;

  @tracked isFiltering = false;

  _pointerId = null;
  _startX = 0;
  _startWidth = 0;

  syncState = modifier(() => {
    this.chatSidebarPanel.syncBodyState();
    if (this.chatSidebarPanel.isVisible) {
      this.chatSidebarPanel.ensureChannelsLoaded();
    }
  });

  get canSearchChat() {
    return Boolean(this.currentUser && this.siteSettings.chat_search_enabled);
  }

  get isThreadView() {
    return Boolean(
      this.chatSidebarPanel.activeThread || this.chatSidebarPanel.loadingThread
    );
  }

  get threadTitle() {
    return (
      this.chatSidebarPanel.activeThread?.title || i18n("chat.thread.label")
    );
  }

  @action
  toggleIsFiltering() {
    this.isFiltering = !this.isFiltering;
  }

  @action
  onResizePointerDown(event) {
    if (!this.chatSidebarPanel.allowResize || event.button !== 0) {
      return;
    }

    event.preventDefault();
    this._pointerId = event.pointerId;
    this._startX = event.clientX;
    this._startWidth = this.chatSidebarPanel.width;

    event.currentTarget.setPointerCapture(event.pointerId);
    this.chatSidebarPanel.setResizing(true);
  }

  @action
  onResizePointerMove(event) {
    if (this._pointerId !== event.pointerId) {
      return;
    }

    // Panel is docked on the right: dragging left increases width.
    const delta = this._startX - event.clientX;
    this.chatSidebarPanel.setWidth(this._startWidth + delta, {
      persist: false,
    });
  }

  @action
  onResizePointerUp(event) {
    if (this._pointerId !== event.pointerId) {
      return;
    }

    if (event.currentTarget.hasPointerCapture(event.pointerId)) {
      event.currentTarget.releasePointerCapture(event.pointerId);
    }

    this._pointerId = null;
    this.chatSidebarPanel.setWidth(this.chatSidebarPanel.width, {
      persist: true,
    });
    this.chatSidebarPanel.setResizing(false);
  }

  @action
  onResizeKeyDown(event) {
    if (!this.chatSidebarPanel.allowResize) {
      return;
    }

    if (event.key === "ArrowLeft") {
      event.preventDefault();
      this.chatSidebarPanel.setWidth(
        this.chatSidebarPanel.width + KEYBOARD_RESIZE_STEP
      );
    } else if (event.key === "ArrowRight") {
      event.preventDefault();
      this.chatSidebarPanel.setWidth(
        this.chatSidebarPanel.width - KEYBOARD_RESIZE_STEP
      );
    }
  }

  @action
  browseChannels() {
    this.chatSidebarPanel.openFullPageRoute("chat.browse.open");
  }

  <template>
    <div class="chat-sidebar-panel__sentinel" {{this.syncState}}></div>

    {{#if this.chatSidebarPanel.isVisible}}
      <aside
        aria-label={{i18n "chat.title_capitalized"}}
        class={{dConcatClass
          "chat-sidebar-panel"
          (if this.chatSidebarPanel.isAboveComposer "--above-composer")
        }}
      >
        {{#if this.chatSidebarPanel.allowResize}}
          <div
            aria-label={{i18n (themePrefix "chat_sidebar.resize_handle")}}
            aria-orientation="vertical"
            aria-valuemax={{this.chatSidebarPanel.maxWidth}}
            aria-valuemin={{this.chatSidebarPanel.minWidth}}
            aria-valuenow={{this.chatSidebarPanel.width}}
            class="chat-sidebar-panel__resizer"
            role="separator"
            tabindex="0"
            {{on "pointerdown" this.onResizePointerDown}}
            {{on "pointermove" this.onResizePointerMove}}
            {{on "pointerup" this.onResizePointerUp}}
            {{on "pointercancel" this.onResizePointerUp}}
            {{on "keydown" this.onResizeKeyDown}}
          ></div>
        {{/if}}

        <div class="chat-sidebar-panel__inner">
          <ChatNavbar as |navbar|>
            {{#if this.isThreadView}}
              <div class="chat-sidebar-panel__subview-header">
                <DButton
                  class="btn-transparent no-text c-navbar__back-button"
                  @action={{this.chatSidebarPanel.closeThread}}
                  @icon="chevron-left"
                  @ariaLabel="chat.return_to_channel"
                  @title="chat.return_to_channel"
                />
                <navbar.Title
                  @icon="discourse-threads"
                  @title={{this.threadTitle}}
                />
              </div>
            {{else}}
              <ChatSidebarChannelSwitcher />
            {{/if}}

            <navbar.Actions as |a|>
              {{#if
                (and
                  (not this.isThreadView) this.chatSidebarPanel.activeChannel
                )
              }}
                {{#if this.canSearchChat}}
                  <a.Filter
                    @channel={{this.chatSidebarPanel.activeChannel}}
                    @isFiltering={{this.isFiltering}}
                    @onToggleFilter={{this.toggleIsFiltering}}
                  />
                {{/if}}
                <a.PinnedMessagesButton
                  @channel={{this.chatSidebarPanel.activeChannel}}
                />
                <a.ThreadsListButton
                  @channel={{this.chatSidebarPanel.activeChannel}}
                />
              {{/if}}

              <DButton
                class="btn-transparent no-text chat-sidebar-panel__drawer-btn"
                @action={{this.chatSidebarPanel.switchToDrawer}}
                @icon="discourse-compress"
                @translatedAriaLabel={{i18n
                  (themePrefix "chat_sidebar.pop_out_drawer")
                }}
                @translatedTitle={{i18n
                  (themePrefix "chat_sidebar.pop_out_drawer")
                }}
              />
              <DButton
                class="btn-transparent no-text chat-sidebar-panel__fullpage-btn"
                @action={{this.chatSidebarPanel.switchToFullPage}}
                @icon="discourse-expand"
                @ariaLabel="chat.open_full_page"
                @title="chat.open_full_page"
              />
              <DButton
                class="btn-transparent no-text chat-sidebar-panel__close-btn"
                @action={{this.chatSidebarPanel.closeSidebar}}
                @icon="xmark"
                @translatedAriaLabel={{i18n
                  (themePrefix "chat_sidebar.close")
                }}
                @translatedTitle={{i18n (themePrefix "chat_sidebar.close")}}
              />
            </navbar.Actions>
          </ChatNavbar>

          <div class="chat-sidebar-panel__body">
            {{#if
              (and
                this.chatSidebarPanel.loadingChannels (not this.isThreadView)
              )
            }}
              <ChatSkeleton />
            {{else if this.chatSidebarPanel.loadingThread}}
              <ChatSkeleton />
            {{else if this.chatSidebarPanel.activeThread}}
              {{#each
                (array this.chatSidebarPanel.activeThread)
                key="id"
                as |thread|
              }}
                <ChatThread
                  @targetMessageId={{this.chatSidebarPanel.targetMessageId}}
                  @thread={{thread}}
                />
              {{/each}}
            {{else if this.chatSidebarPanel.activeChannel}}
              {{#each
                (array this.chatSidebarPanel.activeChannel)
                key="id"
                as |channel|
              }}
                <ChatChannel
                  @channel={{channel}}
                  @disableKeystrokeCapture={{true}}
                  @isFiltering={{this.isFiltering}}
                  @onToggleFilter={{this.toggleIsFiltering}}
                  @targetMessageId={{this.chatSidebarPanel.targetMessageId}}
                />
              {{/each}}
            {{else}}
              <DEmptyState
                @svgContent={{dIcon "d-chat"}}
                @title={{i18n (themePrefix "chat_sidebar.empty_title")}}
              >
                <:tip>
                  <div class="empty-state__tip-text">
                    {{i18n (themePrefix "chat_sidebar.empty_body")}}
                  </div>
                  <DButton
                    class="btn-primary chat-sidebar-panel__browse-btn"
                    @action={{this.browseChannels}}
                    @label="chat.channels_list_popup.browse"
                  />
                </:tip>
              </DEmptyState>
            {{/if}}
          </div>
        </div>
      </aside>
    {{/if}}
  </template>
}
