import { apiInitializer } from "discourse/lib/api";
import ChatSidebarHeaderIcon from "../components/chat-sidebar-header-icon";
import ChatSidebarPanel from "../components/chat-sidebar-panel";
import DockToSidebarButton from "../components/dock-to-sidebar-button";

export default apiInitializer("1.34.0", (api) => {
  const siteSettings = api.container.lookup("service:site-settings");
  if (!siteSettings?.chat_enabled) {
    return;
  }

  const chatSidebarPanel = api.container.lookup("service:chat-sidebar-panel");
  if (!chatSidebarPanel?.canUseChat) {
    return;
  }

  // Replace the standard chat header icon (or optionally add it for anonymous
  // public chat) with our 3-mode aware wrapper.
  const currentUser = api.getCurrentUser();
  if (api.headerIcons.has("chat")) {
    api.headerIcons.delete("chat");
    api.headerIcons.add("chat", ChatSidebarHeaderIcon, {
      after: "search",
      before: "hamburger",
    });
  } else if (!currentUser && settings.show_header_icon_for_anon) {
    api.headerIcons.add("chat", ChatSidebarHeaderIcon, {
      after: "search",
      before: "hamburger",
    });
  }

  // Render the right-hand chat sidebar panel.
  api.renderInOutlet("below-footer", ChatSidebarPanel);

  // Add a "Dock to side panel" button to both overlay drawer and full-page channel/thread navbars.
  api.renderInOutlet("chat-channel-navbar-actions", DockToSidebarButton);
  api.renderInOutlet("chat-thread-navbar-actions", DockToSidebarButton);

  // Allow user cards to work inside the embedded chat sidebar.
  api.addCardClickListenerSelector(".chat-sidebar-panel");

  // Keep body class in sync on route transitions and drawer open/close.
  api.onPageChange(() => {
    chatSidebarPanel.syncBodyState();
  });

  api.addChatDrawerStateCallback(() => {
    chatSidebarPanel.syncBodyState();
  });
});
