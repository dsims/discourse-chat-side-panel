import Component from "@glimmer/component";
import { action } from "@ember/object";
import { service } from "@ember/service";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";

export default class DockToSidebarButton extends Component {
  @service chatSidebarPanel;
  @service chatStateManager;

  get shouldDisplay() {
    if (!this.chatSidebarPanel.canUseSidebar) {
      return false;
    }

    // Show in full-page chat or expanded overlay drawer (not inside our own sidebar).
    return (
      this.chatStateManager.isFullPageActive ||
      (this.chatStateManager.isDrawerActive &&
        this.chatStateManager.isDrawerExpanded)
    );
  }

  @action
  dock() {
    this.chatSidebarPanel.dockToSidebar(
      this.args.outletArgs?.channel,
      this.args.outletArgs?.thread
    );
  }

  <template>
    {{#if this.shouldDisplay}}
      <DButton
        class="btn-transparent no-text c-navbar__dock-sidebar-button"
        @action={{this.dock}}
        @icon="discourse-sidebar"
        @translatedAriaLabel={{i18n
          (themePrefix "chat_sidebar.dock_to_sidebar")
        }}
        @translatedTitle={{i18n (themePrefix "chat_sidebar.dock_to_sidebar")}}
      />
    {{/if}}
  </template>
}
