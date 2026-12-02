#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#include <glib/gstdio.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  GtkWindow* window;
  char** dart_entrypoint_arguments;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static gchar* window_state_path() {
  const gchar* state = g_get_user_state_dir();
  if (g_path_is_absolute(state)) {
    return g_build_filename(state, "todorbit", "window.ini", nullptr);
  }
  return g_build_filename(g_get_home_dir(), ".local", "state", "todorbit",
                          "window.ini", nullptr);
}

static void restore_window_state(GtkWindow* window) {
  g_autofree gchar* path = window_state_path();
  g_autoptr(GKeyFile) state = g_key_file_new();
  if (!g_key_file_load_from_file(state, path, G_KEY_FILE_NONE, nullptr)) return;

  int width = g_key_file_get_integer(state, "Window", "width", nullptr);
  int height = g_key_file_get_integer(state, "Window", "height", nullptr);
  if (width >= 320 && height >= 240 && width <= 8192 && height <= 8192) {
    gtk_window_set_default_size(window, width, height);
  }
  if (g_key_file_get_boolean(state, "Window", "maximized", nullptr)) {
    gtk_window_maximize(window);
  }
}

// Save only when the ordinary window manager close action is requested.
static gboolean save_window_state(GtkWidget* widget, GdkEvent*, gpointer) {
  auto* window = GTK_WINDOW(widget);
  g_autofree gchar* path = window_state_path();
  g_autofree gchar* directory = g_path_get_dirname(path);
  g_autoptr(GKeyFile) state = g_key_file_new();
  g_key_file_load_from_file(state, path, G_KEY_FILE_NONE, nullptr);

  gboolean maximized = gtk_window_is_maximized(window);
  if (!maximized) {
    int width;
    int height;
    gtk_window_get_size(window, &width, &height);
    g_key_file_set_integer(state, "Window", "width", width);
    g_key_file_set_integer(state, "Window", "height", height);
  }
  g_key_file_set_boolean(state, "Window", "maximized", maximized);

  g_autofree gchar* contents = g_key_file_to_data(state, nullptr, nullptr);
  if (g_mkdir_with_parents(directory, 0700) != 0 ||
      !g_file_set_contents(path, contents, -1, nullptr)) {
    g_warning("Could not save Todorbit window state");
  }
  return FALSE;
}

static void chooser_response(GtkNativeDialog* dialog, gint response,
                             gpointer data) {
  auto* call = FL_METHOD_CALL(data);
  if (response != GTK_RESPONSE_ACCEPT) {
    fl_method_call_respond_success(call, nullptr, nullptr);
  } else {
    g_autofree gchar* filename =
        gtk_file_chooser_get_filename(GTK_FILE_CHOOSER(dialog));
    if (filename == nullptr || !g_utf8_validate(filename, -1, nullptr)) {
      fl_method_call_respond_error(call, "invalid_path",
                                   "Choose a local file with a UTF-8 path.",
                                   nullptr, nullptr);
    } else {
      g_autoptr(FlValue) value = fl_value_new_string(filename);
      fl_method_call_respond_success(call, value, nullptr);
    }
  }
  gtk_native_dialog_destroy(dialog);
  g_object_unref(dialog);
}

static void handle_file_dialog(FlMethodChannel*, FlMethodCall* call,
                               gpointer data) {
  auto* window = GTK_WINDOW(data);
  const gchar* method = fl_method_call_get_name(call);
  if (g_str_equal(method, "openResource")) {
    FlValue* argument = fl_method_call_get_args(call);
    const gchar* uri = fl_value_get_type(argument) == FL_VALUE_TYPE_STRING
                           ? fl_value_get_string(argument)
                           : nullptr;
    g_autoptr(GError) error = nullptr;
    if (uri == nullptr ||
        !gtk_show_uri_on_window(window, uri, GDK_CURRENT_TIME, &error)) {
      fl_method_call_respond_error(call, "open_failed",
                                   "No application could open this resource.",
                                   nullptr, nullptr);
    } else {
      fl_method_call_respond_success(call, nullptr, nullptr);
    }
    return;
  }

  const bool database = g_str_equal(method, "openDatabase") ||
                        g_str_equal(method, "saveDatabase");
  const bool settings = g_str_equal(method, "openSettings") ||
                        g_str_equal(method, "saveSettings");
  const bool save = g_str_has_prefix(method, "save");
  const bool folder = g_str_equal(method, "openFolder");
  if (!database && !settings && !folder && !g_str_equal(method, "openFile")) {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }

  GtkFileChooserAction action = GTK_FILE_CHOOSER_ACTION_OPEN;
  if (save) action = GTK_FILE_CHOOSER_ACTION_SAVE;
  if (folder) action = GTK_FILE_CHOOSER_ACTION_SELECT_FOLDER;
  const gchar* title = folder ? "Choose folder" : save ? "Export" : "Choose file";
  GtkFileChooserNative* dialog = gtk_file_chooser_native_new(
      title, window, action, save ? "_Save" : "_Open", "_Cancel");
  auto* chooser = GTK_FILE_CHOOSER(dialog);
  gtk_native_dialog_set_modal(GTK_NATIVE_DIALOG(dialog), TRUE);
  gtk_file_chooser_set_local_only(chooser, TRUE);
  if (database || settings) {
    GtkFileFilter* filter = gtk_file_filter_new();
    gtk_file_filter_set_name(filter, database ? "SQLite database" : "JSON settings");
    gtk_file_filter_add_pattern(filter, database ? "*.sqlite" : "*.json");
    gtk_file_chooser_add_filter(chooser, filter);
    if (!save) {
      GtkFileFilter* all = gtk_file_filter_new();
      gtk_file_filter_set_name(all, "All files");
      gtk_file_filter_add_pattern(all, "*");
      gtk_file_chooser_add_filter(chooser, all);
    }
  }
  if (save) {
    gtk_file_chooser_set_do_overwrite_confirmation(chooser, TRUE);
    gtk_file_chooser_set_current_name(
        chooser, database ? "Todorbit-backup.sqlite" : "Todorbit-settings.json");
  }
  g_signal_connect_data(
      dialog, "response", G_CALLBACK(chooser_response), g_object_ref(call),
      [](gpointer value, GClosure*) { g_object_unref(value); },
      G_CONNECT_DEFAULT);
  gtk_native_dialog_show(GTK_NATIVE_DIALOG(dialog));
}

static void on_first_frame(GtkWidget* window, FlView*) {
  gtk_widget_show(window);
}

static void on_window_destroy(GtkWidget*, MyApplication* self) {
  self->window = nullptr;
}

static void my_application_activate(GApplication* application) {
  auto* self = MY_APPLICATION(application);
  if (self->window != nullptr) {
    if (gtk_widget_get_visible(GTK_WIDGET(self->window))) {
      gtk_window_present(self->window);
    }
    return;
  }

  auto* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  self->window = window;
  g_signal_connect_object(window, "destroy", G_CALLBACK(on_window_destroy),
                          self, G_CONNECT_DEFAULT);
  gtk_window_set_title(window, "Todorbit");
  gtk_window_set_icon_name(window, APPLICATION_ID);
  gtk_window_set_default_size(window, 1280, 800);
  restore_window_state(window);
  g_signal_connect(window, "delete-event", G_CALLBACK(save_window_state), nullptr);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);
  FlView* view = fl_view_new(project);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(on_first_frame),
                           window);
  gtk_widget_realize(GTK_WIDGET(view));
  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlEngine* engine = fl_view_get_engine(view);
  g_autoptr(FlMethodChannel) channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(engine), "life_manager/file_dialog",
      FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, handle_file_dialog, window,
                                            nullptr);
  gtk_widget_grab_focus(GTK_WIDGET(view));
}

static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  auto* self = MY_APPLICATION(application);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);
  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register Todorbit: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }
  g_application_activate(application);
  *exit_status = 0;
  return TRUE;
}

static void my_application_shutdown(GApplication* application) {
  auto* self = MY_APPLICATION(application);
  // Flutter's GTK quit path detaches the application from its windows.
  // Destroy the remaining view before process exit so its GL context and
  // renderer can shut down before graphics-library static destructors run.
  if (self->window != nullptr) {
    gtk_widget_destroy(GTK_WIDGET(self->window));
  }
  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

static void my_application_dispose(GObject* object) {
  auto* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication*) {}

MyApplication* my_application_new() {
  g_set_prgname(APPLICATION_ID);
  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, nullptr));
}
