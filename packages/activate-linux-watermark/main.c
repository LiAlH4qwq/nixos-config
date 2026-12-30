#include <gtk/gtk.h>
#include <gtk-layer-shell.h>
#include <locale.h>
#include <stdio.h>
#include <stdlib.h>

typedef struct {
  char *title;
  char *build;
  char *notice;
  double text_scale;
  GtkLayerShellLayer layer;
  GtkCssProvider *css;
  GPtrArray *windows;
} Watermark;

static int scaled(int value, double scale) {
  return (int)(value * scale + 0.5);
}

static GtkLayerShellLayer parse_layer(const char *value, gboolean *ok) {
  *ok = TRUE;
  if (g_ascii_strcasecmp(value, "background") == 0) {
    return GTK_LAYER_SHELL_LAYER_BACKGROUND;
  }
  if (g_ascii_strcasecmp(value, "bottom") == 0) {
    return GTK_LAYER_SHELL_LAYER_BOTTOM;
  }
  if (g_ascii_strcasecmp(value, "top") == 0) {
    return GTK_LAYER_SHELL_LAYER_TOP;
  }
  if (g_ascii_strcasecmp(value, "overlay") == 0) {
    return GTK_LAYER_SHELL_LAYER_OVERLAY;
  }
  *ok = FALSE;
  return GTK_LAYER_SHELL_LAYER_OVERLAY;
}

static gboolean on_delete(GtkWidget *widget, GdkEvent *event, gpointer data) {
  (void)widget;
  (void)event;
  (void)data;
  return TRUE;
}

static void add_label(GtkWidget *box, const char *text, const char *name) {
  GtkWidget *label = gtk_label_new(text);
  gtk_widget_set_name(label, name);
  gtk_label_set_xalign(GTK_LABEL(label), 1.0f);
  gtk_widget_set_halign(label, GTK_ALIGN_END);
  gtk_label_set_selectable(GTK_LABEL(label), FALSE);
  gtk_box_pack_start(GTK_BOX(box), label, FALSE, FALSE, 0);
}

static GtkWidget *create_window(Watermark *wm, GdkMonitor *monitor) {
  GtkWidget *window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
  gtk_window_set_decorated(GTK_WINDOW(window), FALSE);
  gtk_window_set_resizable(GTK_WINDOW(window), FALSE);
  gtk_window_set_skip_taskbar_hint(GTK_WINDOW(window), TRUE);
  gtk_window_set_skip_pager_hint(GTK_WINDOW(window), TRUE);
  gtk_window_set_accept_focus(GTK_WINDOW(window), FALSE);
  gtk_window_set_focus_on_map(GTK_WINDOW(window), FALSE);

  GdkScreen *screen = gtk_widget_get_screen(window);
  GdkVisual *visual = gdk_screen_get_rgba_visual(screen);
  if (visual != NULL) {
    gtk_widget_set_visual(window, visual);
  }
  gtk_widget_set_app_paintable(window, TRUE);

  gtk_layer_init_for_window(GTK_WINDOW(window));
  gtk_layer_set_namespace(GTK_WINDOW(window), "activate-linux");
  gtk_layer_set_layer(GTK_WINDOW(window), wm->layer);
  gtk_layer_set_monitor(GTK_WINDOW(window), monitor);
  gtk_layer_set_anchor(GTK_WINDOW(window), GTK_LAYER_SHELL_EDGE_RIGHT, TRUE);
  gtk_layer_set_anchor(GTK_WINDOW(window), GTK_LAYER_SHELL_EDGE_BOTTOM, TRUE);
  int margin = scaled(24, wm->text_scale);
  gtk_layer_set_margin(GTK_WINDOW(window), GTK_LAYER_SHELL_EDGE_RIGHT, margin);
  gtk_layer_set_margin(GTK_WINDOW(window), GTK_LAYER_SHELL_EDGE_BOTTOM, margin);
  gtk_layer_set_keyboard_mode(GTK_WINDOW(window),
                              GTK_LAYER_SHELL_KEYBOARD_MODE_NONE);
  gtk_layer_set_respect_close(GTK_WINDOW(window), TRUE);
  g_signal_connect(window, "delete-event", G_CALLBACK(on_delete), NULL);

  GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
  gtk_widget_set_name(box, "watermark");
  add_label(box, wm->title, "watermark-title");
  add_label(box, wm->build, "watermark-line");
  add_label(box, wm->notice, "watermark-line");
  gtk_container_add(GTK_CONTAINER(window), box);
  gtk_widget_show_all(window);
  return window;
}

static void clear_windows(Watermark *wm) {
  for (guint i = 0; i < wm->windows->len; i++) {
    GtkWidget *window = g_ptr_array_index(wm->windows, i);
    gtk_widget_destroy(window);
  }
  g_ptr_array_set_size(wm->windows, 0);
}

static void rebuild_windows(Watermark *wm) {
  clear_windows(wm);
  GdkDisplay *display = gdk_display_get_default();
  int n = gdk_display_get_n_monitors(display);
  for (int i = 0; i < n; i++) {
    GdkMonitor *monitor = gdk_display_get_monitor(display, i);
    g_ptr_array_add(wm->windows, create_window(wm, monitor));
  }
}

static void on_monitor_changed(GdkDisplay *display, GdkMonitor *monitor,
                               gpointer data) {
  (void)display;
  (void)monitor;
  rebuild_windows((Watermark *)data);
}

static void install_css(Watermark *wm) {
  wm->css = gtk_css_provider_new();
  char *css = g_strdup_printf(
      "window { background-color: transparent; }\n"
      "#watermark {\n"
      "  background-color: transparent;\n"
      "  padding: 0;\n"
      "}\n"
      "#watermark-title, #watermark-line {\n"
      "  color: #ffffff;\n"
      "  text-shadow: 0 1px 2px rgba(0, 0, 0, 0.85);\n"
      "}\n"
      "#watermark-title {\n"
      "  font-size: %dpx;\n"
      "  font-weight: 700;\n"
      "}\n"
      "#watermark-line {\n"
      "  font-size: %dpx;\n"
      "  font-weight: 500;\n"
      "}\n",
      scaled(15, wm->text_scale), scaled(11, wm->text_scale));
  GError *error = NULL;
  if (!gtk_css_provider_load_from_data(wm->css, css, -1, &error)) {
    fprintf(stderr, "activate-linux-watermark: CSS error: %s\n",
            error != NULL ? error->message : "unknown");
    g_clear_error(&error);
  }
  g_free(css);
  gtk_style_context_add_provider_for_screen(
      gdk_screen_get_default(), GTK_STYLE_PROVIDER(wm->css),
      GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
}

int main(int argc, char **argv) {
  if (setlocale(LC_ALL, "C.UTF-8") == NULL) {
    setlocale(LC_ALL, "");
  }
  char *title = "NixOS";
  char *build = "内部版本 26.11";
  char *notice = "该副本符合 MIT 协议";
  double text_scale = 1.0;
  char *layer_name = "overlay";
  GOptionEntry entries[] = {
      {"title", 0, 0, G_OPTION_ARG_STRING, &title, "First line", "TEXT"},
      {"build", 0, 0, G_OPTION_ARG_STRING, &build, "Build line", "TEXT"},
      {"notice", 0, 0, G_OPTION_ARG_STRING, &notice, "Notice line", "TEXT"},
      {"text-scale", 0, 0, G_OPTION_ARG_DOUBLE, &text_scale, "Text scale",
       "NUMBER"},
      {"layer", 0, 0, G_OPTION_ARG_STRING, &layer_name,
       "Layer-shell layer (background, bottom, top, overlay)", "NAME"},
      {NULL},
  };
  GOptionContext *context = g_option_context_new("- desktop watermark");
  g_option_context_add_main_entries(context, entries, NULL);
  GError *error = NULL;
  if (!g_option_context_parse(context, &argc, &argv, &error)) {
    fprintf(stderr, "activate-linux-watermark: %s\n", error->message);
    g_clear_error(&error);
    g_option_context_free(context);
    return 2;
  }
  g_option_context_free(context);
  if (text_scale < 0.5) {
    text_scale = 0.5;
  }
  gboolean layer_ok = FALSE;
  GtkLayerShellLayer layer = parse_layer(layer_name, &layer_ok);
  if (!layer_ok) {
    fprintf(stderr, "activate-linux-watermark: unknown layer '%s'\n",
            layer_name);
    return 2;
  }

  gtk_init(&argc, &argv);
  if (!gtk_layer_is_supported()) {
    fprintf(stderr,
            "activate-linux-watermark: layer-shell is not supported by the "
            "current display server\n");
    return 1;
  }

  Watermark wm = {
      .title = title,
      .build = build,
      .notice = notice,
      .text_scale = text_scale,
      .layer = layer,
      .css = NULL,
      .windows = g_ptr_array_new(),
  };
  install_css(&wm);
  rebuild_windows(&wm);

  GdkDisplay *display = gdk_display_get_default();
  g_signal_connect(display, "monitor-added", G_CALLBACK(on_monitor_changed),
                   &wm);
  g_signal_connect(display, "monitor-removed", G_CALLBACK(on_monitor_changed),
                   &wm);

  gtk_main();
  clear_windows(&wm);
  g_ptr_array_free(wm.windows, TRUE);
  g_object_unref(wm.css);
  return 0;
}
