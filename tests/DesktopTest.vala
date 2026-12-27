/* usage: desktop-test pages|wallpaper */

[CCode (cname = "g_assert_cmpint", cheader_filename = "glib.h")]
extern void assert_cmpint64 (int64 n1, CompareOperator cmp, int64 n2);

delegate bool Condition ();

void wait_until (Condition condition) {
    var deadline = get_monotonic_time () + 5 * TimeSpan.SECOND;
    while (!condition ()) {
        assert_cmpint64 (get_monotonic_time (), CompareOperator.LT, deadline);
        if (!MainContext.default ().iteration (false)) {
            Thread.usleep (2000);
        }
    }
}

void spin (uint milliseconds) {
    var deadline = get_monotonic_time () + milliseconds * TimeSpan.MILLISECOND;
    while (get_monotonic_time () < deadline) {
        if (!MainContext.default ().iteration (false)) {
            Thread.usleep (2000);
        }
    }
}

Gee.ArrayList<Gtk.Widget> find_all (Gtk.Widget root, Type type) {
    var found = new Gee.ArrayList<Gtk.Widget> ();
    if (root.get_type ().is_a (type)) {
        found.add (root);
    }

    for (var child = root.get_first_child (); child != null; child = child.get_next_sibling ()) {
        found.add_all (find_all (child, type));
    }

    return found;
}

Gtk.CheckButton check_labelled (Gtk.Widget root, string label) {
    foreach (var widget in find_all (root, typeof (Gtk.CheckButton))) {
        var check = (Gtk.CheckButton) widget;
        if (check.label == label || check.tooltip_text == label) {
            return check;
        }
    }

    error ("no check button %s", label);
}

/* The thumbnailer is called synchronously, so the stand-in answers from its own thread */
[DBus (name = "org.freedesktop.thumbnails.Thumbnailer1")]
public class FakeThumbnailer : Object {
    public signal void ready (uint32 handle, string[] uris);
    public signal void finished (uint32 handle);

    public static int queued = 0;
    private uint32 last = 0;

    public uint32 queue (string[] uris, string[] mime_types, string flavor, string scheduler,
                         uint32 handle_to_unqueue) throws DBusError, IOError {
        assert_cmpstr (mime_types[0], CompareOperator.EQ, "image/png");
        AtomicInt.inc (ref queued);
        return ++last;
    }

    public void dequeue (uint32 handle) throws DBusError, IOError {}
}

/* The date and time widgets ask the desktop portal for the clock format */
[DBus (name = "org.freedesktop.portal.Settings")]
public class FakePortal : Object {
    public Variant read_one (string space, string key) throws DBusError, IOError {
        switch (key) {
            case "color-scheme":
                return new Variant.uint32 (0);
            case "clock-format":
                return new Variant.string ("24h");
            default:
                throw new IOError.NOT_FOUND ("no such setting");
        }
    }

    public Variant read (string space, string key) throws DBusError, IOError {
        return new Variant.variant (read_one (space, key));
    }
}

void start_fake_thumbnailer () {
    var ready = new AsyncQueue<string> ();
    new Thread<void> ("thumbnailer", () => {
        var context = new MainContext ();
        context.push_thread_default ();
        try {
            var connection = new DBusConnection.for_address_sync (
                Environment.get_variable ("DBUS_SESSION_BUS_ADDRESS"),
                DBusConnectionFlags.AUTHENTICATION_CLIENT | DBusConnectionFlags.MESSAGE_BUS_CONNECTION);
            connection.register_object ("/org/freedesktop/thumbnails/Thumbnailer1", new FakeThumbnailer ());
            connection.call_sync ("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                                  "RequestName",
                                  new Variant ("(su)", "org.freedesktop.thumbnails.Thumbnailer1", 0), null,
                                  DBusCallFlags.NONE, -1);
            connection.register_object ("/org/freedesktop/portal/desktop", new FakePortal ());
            connection.call_sync ("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                                  "RequestName", new Variant ("(su)", "org.freedesktop.portal.Desktop", 0), null,
                                  DBusCallFlags.NONE, -1);
            ready.push ("ready");
            new MainLoop (context).run ();
        } catch (Error e) {
            error (e.message);
        }
    });
    ready.pop ();
}

PantheonShell.Plug plug;
Gtk.Widget panel;

Gtk.Widget page (string name) {
    var stack = (Gtk.Stack) find_all (panel, typeof (Gtk.Stack))[0];
    plug.search_callback (name);
    assert_cmpstr (stack.visible_child_name, CompareOperator.EQ, name);
    spin (50);
    return stack.visible_child;
}

void test_search () {
    Gee.TreeMap<string, string>? results = null;
    plug.search.begin ("", (obj, res) => results = plug.search.end (res));
    wait_until (() => results != null);
    // Every result leads to a page the panel has
    foreach (var location in results.values) {
        page (location);
    }

    assert_cmpstr (results["Desktop → Appearance → Accent Color"], CompareOperator.EQ, "appearance");
    assert_cmpstr (results["Desktop → Applications → Home Screen"], CompareOperator.EQ, "applications");
}

void test_appearance () {
    var view = page ("appearance");
    var scheme = new Settings ("io.elementary.settings-daemon.prefers-color-scheme");
    var interface_settings = new Settings ("io.elementary.settings-daemon.interface");

    Gtk.ToggleButton? glass = null;
    foreach (var widget in find_all (view, typeof (Gtk.ToggleButton))) {
        var button = (Gtk.ToggleButton) widget;
        if (button.action_target != null && button.action_target.get_string () == "stained-glass") {
            glass = button;
        }
    }
    glass.clicked ();
    assert_cmpstr (interface_settings.get_string ("theme"), CompareOperator.EQ, "stained-glass");
    var previews = 0;
    foreach (var widget in find_all (view, typeof (Gtk.Widget))) {
        if (widget.get_css_name () == "desktop-preview" && widget.has_css_class ("glass")) {
            previews++;
        }
    }
    assert_cmpint (previews, CompareOperator.EQ, 2);
    interface_settings.reset ("theme");
    assert_false (glass.active);

    foreach (var widget in find_all (view, typeof (Gtk.ToggleButton))) {
        var button = (Gtk.ToggleButton) widget;
        if (button.action_target != null && button.action_target.get_string () == "tokyo") {
            button.clicked ();
        }
    }
    assert_cmpstr (interface_settings.get_string ("theme"), CompareOperator.EQ, "tokyo");
    var square = 0;
    foreach (var widget in find_all (view, typeof (Gtk.Widget))) {
        if (widget.get_css_name () == "desktop-preview" && widget.has_css_class ("tokyo")) {
            square++;
        }
    }
    assert_cmpint (square, CompareOperator.EQ, 2);
    interface_settings.reset ("theme");

    check_labelled (view, "Sunset to Sunrise").activate ();
    assert_cmpstr (scheme.get_string ("prefer-dark-schedule"), CompareOperator.EQ, "sunset-to-sunrise");
    check_labelled (view, "Grape").activate ();
    assert_cmpstr (interface_settings.get_string ("accent-color"), CompareOperator.EQ, "purple");
    check_labelled (view, "Automatic based on wallpaper").activate ();
    assert_cmpstr (interface_settings.get_string ("accent-color"), CompareOperator.EQ, "automatic");

    var pickers = find_all (view, typeof (Granite.TimePicker));
    var from = (Granite.TimePicker) pickers[0];
    from.time = new DateTime.local (1, 1, 1, 22, 45, 0);
    from.time_changed ();
    assert_cmpfloat (scheme.get_double ("prefer-dark-schedule-from"), CompareOperator.EQ, 22.75);
    var to = (Granite.TimePicker) pickers[1];
    to.time = new DateTime.local (1, 1, 1, 7, 30, 0);
    to.time_changed ();
    assert_cmpfloat (scheme.get_double ("prefer-dark-schedule-to"), CompareOperator.EQ, 7.5);

    var switches = find_all (view, typeof (Granite.SwitchModelButton));
    ((Granite.SwitchModelButton) switches[0]).active = true;
    assert_true (new Settings ("io.elementary.desktop.background").get_boolean ("dim-wallpaper-in-dark-style"));
    ((Granite.SwitchModelButton) switches[1]).active = true;
    assert_cmpstr (new Settings ("io.elementary.settings-daemon.a11y").get_string ("reduced-motion"),
                   CompareOperator.EQ, "reduce");
    ((Granite.SwitchModelButton) switches[2]).active = true;
    assert_false (new Settings ("org.gnome.desktop.interface").get_boolean ("overlay-scrolling"));

    var wm = new Settings ("org.gnome.desktop.wm.preferences");
    var controls = (Gtk.DropDown) find_all (view, typeof (Gtk.DropDown))[0];
    controls.selected = 2;
    assert_cmpstr (wm.get_string ("button-layout"), CompareOperator.EQ, ":minimize,maximize,close");
    wm.set_string ("button-layout", "close,minimize,maximize:");
    wait_until (() => controls.selected == 1);
}

void test_dock () {
    var view = page ("dock");
    var dock = new Settings ("io.elementary.dock");
    check_labelled (view, "Large").active = true;
    assert_cmpint (dock.get_int ("icon-size"), CompareOperator.EQ, 64);
    check_labelled (view, "Small").active = true;
    assert_cmpint (dock.get_int ("icon-size"), CompareOperator.EQ, 32);
    dock.set_int ("icon-size", 48);
    assert_true (check_labelled (view, "Default").active);
    // A size set by hand ticks none of the three
    dock.set_int ("icon-size", 40);
    assert_false (check_labelled (view, "Default").active);
    assert_false (check_labelled (view, "Small").active);

    string[,] modes = {
        { "When not being used", "always" },
        { "When any window overlaps the dock", "overlapping-window" },
        { "When the focused window overlaps the dock", "overlapping-focus-window" },
        { "When the focused window is maximized", "maximized-focus-window" },
        { "Never", "never" }
    };
    for (int i = 0; i < modes.length[0]; i++) {
        check_labelled (view, modes[i, 0]).active = true;
        assert_cmpstr (dock.get_string ("autohide-mode"), CompareOperator.EQ, modes[i, 1]);
    }

    check_labelled (view, "Accessibility").active = true;
    assert_true (new Settings ("io.elementary.desktop.quick-settings").get_boolean ("show-a11y"));
    check_labelled (view, "Num Lock").active = true;
    assert_true (new Settings ("io.elementary.wingpanel.keyboard").get_boolean ("numlock"));
    var switches = find_all (view, typeof (Gtk.Switch));
    var panel_settings = new Settings ("io.elementary.desktop.wingpanel");
    ((Gtk.Switch) switches[0]).active = false;
    assert_false (panel_settings.get_boolean ("use-transparency"));
    ((Gtk.Switch) switches[1]).active = true;
    assert_true (panel_settings.get_boolean ("scroll-to-switch-workspaces"));
}

void test_applications () {
    var settings = new Settings (PantheonShell.Applications.SCHEMA);
    assert_true (PantheonShell.Applications.is_supported ());
    var view = page ("applications");
    var checks = find_all (view, typeof (Gtk.CheckButton));
    var menu = (Gtk.CheckButton) checks[0];
    var home = (Gtk.CheckButton) checks[1];
    assert_true (menu.active);
    var home_only = check_labelled (view, "Large");
    assert_false (home_only.is_drawable ());

    home.active = true;
    assert_cmpstr (settings.get_string ("launcher-style"), CompareOperator.EQ, "home-screen");
    spin (100);
    home_only.active = true;
    assert_cmpint (settings.get_int ("home-icon-size"), CompareOperator.EQ, 128);
    settings.set_int ("home-icon-size", 64);
    assert_true (check_labelled (view, "Small").active);
    check_labelled (view, "All displays").active = true;
    assert_cmpstr (settings.get_string ("home-monitors"), CompareOperator.EQ, "all");
    check_labelled (view, "My own order").active = true;
    assert_cmpstr (settings.get_string ("home-sort"), CompareOperator.EQ, "custom");

    // The panel button cannot be switched off while the menu key opens the menu from it
    var button_switch = (Gtk.Switch) find_all (view, typeof (Gtk.Switch))[2];
    button_switch.active = true;
    assert_true (settings.get_boolean ("home-keep-panel-button"));
    button_switch.active = false;
    assert_false (settings.get_boolean ("home-keep-panel-button"));
    settings.set_string ("home-super-action", "menu");
    wait_until (() => !button_switch.sensitive);
    assert_true (button_switch.active);
    assert_false (settings.get_boolean ("home-keep-panel-button"));
}

void test_multitasking () {
    var view = page ("multitasking");
    var behavior = new Settings ("io.elementary.desktop.wm.behavior");
    check_labelled (view, "When maximizing").active = true;
    assert_true (behavior.get_boolean ("move-maximized-workspace"));
    ((Gtk.SpinButton) find_all (view, typeof (Gtk.SpinButton))[0]).value = 12;
    assert_cmpint (behavior.get_int ("tiling-gap"), CompareOperator.EQ, 12);

    // Each corner keeps its own command in the one shared key
    var combos = find_all (view, typeof (Gtk.ComboBoxText));
    var revealers = find_all (view, typeof (Gtk.Revealer));
    var entries = find_all (view, typeof (Gtk.Entry));
    ((Gtk.ComboBoxText) combos[0]).active_id = "custom-command";
    assert_cmpstr (behavior.get_string ("hotcorner-topleft"), CompareOperator.EQ, "custom-command");
    assert_true (((Gtk.Revealer) revealers[0]).reveal_child);
    ((Gtk.Entry) entries[0]).text = "first";
    ((Gtk.Entry) entries[1]).text = "second";
    ((Gtk.Entry) entries[0]).text = "changed";
    var saved = behavior.get_string ("hotcorner-custom-command");
    assert_true ("hotcorner-topleft:changed" in saved);
    assert_true ("hotcorner-topright:second" in saved);
    assert_false ("first" in saved);

    behavior.set_string ("hotcorner-custom-command", "hotcorner-bottomleft:from elsewhere");
    wait_until (() => ((Gtk.Entry) entries[2]).text == "from elsewhere");
    assert_cmpstr (((Gtk.Entry) entries[0]).text, CompareOperator.EQ, "");
}

void test_text () {
    var view = page ("text");
    var settings = new Settings ("org.gnome.desktop.interface");
    var scale = (Gtk.Scale) find_all (view, typeof (Gtk.Scale))[0];
    scale.adjustment.value = 1.1;
    scale.adjustment.value = 1.25;
    // Written once the slider rests
    assert_cmpfloat (settings.get_double ("text-scaling-factor"), CompareOperator.EQ, 1.0);
    wait_until (() => settings.get_double ("text-scaling-factor") == 1.25);

    var fonts = find_all (view, typeof (Gtk.FontDialogButton));
    ((Gtk.FontDialogButton) fonts[0]).font_desc = Pango.FontDescription.from_string ("Serif");
    assert_cmpstr (settings.get_string ("font-name"), CompareOperator.EQ, "Serif 9");
    ((Gtk.FontDialogButton) fonts[1]).font_desc = Pango.FontDescription.from_string ("Monospace Bold");
    assert_cmpstr (settings.get_string ("monospace-font-name"), CompareOperator.EQ, "Monospace Bold 10");
}

File picture (string dir, string name) {
    DirUtils.create_with_parents (dir, 0700);
    var pixbuf = new Gdk.Pixbuf (Gdk.Colorspace.RGB, false, 8, 32, 18);
    pixbuf.fill (0x336699ffu);
    var path = Path.build_filename (dir, name);
    try {
        pixbuf.save (path, "png");
    } catch (Error e) {
        error (e.message);
    }

    return File.new_for_path (path);
}

int position_of (Gtk.GridView grid, string suffix) {
    for (uint i = 0; i < grid.model.get_n_items (); i++) {
        var container = (PantheonShell.WallpaperContainer) grid.model.get_item (i);
        if (container.uri != null && container.uri.has_suffix (suffix)) {
            return (int) i;
        }
    }

    return -1;
}

void test_wallpaper_files () {
    var directory = PantheonShell.WallpaperOperation.get_local_bg_directory ();
    assert_cmpstr (PantheonShell.WallpaperOperation.get_bg_directories ()[0], CompareOperator.EQ, directory);

    var outside = picture (Environment.get_home_dir (), "outside.png");
    assert_false (PantheonShell.WallpaperOperation.get_is_file_in_bg_dir (outside));
    var copy = PantheonShell.WallpaperOperation.copy_for_library (outside);
    assert_true (copy.query_exists ());
    assert_true (copy.get_basename ().has_suffix ("-outside.png"));
    assert_true (PantheonShell.WallpaperOperation.get_is_file_in_bg_dir (copy));

    try {
        var info = copy.query_info ("standard::*", FileQueryInfoFlags.NONE);
        assert_true (PantheonShell.IOHelper.is_valid_file_type (info));
        info.set_content_type ("text/plain");
        assert_false (PantheonShell.IOHelper.is_valid_file_type (info));
        info = File.new_for_path (directory).query_info ("standard::*", FileQueryInfoFlags.NONE);
        assert_false (PantheonShell.IOHelper.is_valid_file_type (info));
    } catch (Error e) {
        error (e.message);
    }

    assert_cmpuint (PantheonShell.SolidColorContainer.rgba_to_pixel ({ 1.0f, 0.0f, 1.0f, 1.0f }),
                    CompareOperator.EQ, 0xff00ffffu);
}

void test_choose_and_remove () {
    var background = new Settings ("org.gnome.desktop.background");
    var directory = PantheonShell.WallpaperOperation.get_local_bg_directory ();
    var first = picture (directory, "first.png");
    var second = picture (directory + "nested", "second.png");
    FileUtils.set_contents (directory + "notes.txt", "not a picture");

    var view = page ("wallpaper");
    plug.shown ();
    var grid = (Gtk.GridView) find_all (view, typeof (Gtk.GridView))[0];
    wait_until (() => position_of (grid, "first.png") >= 0 && position_of (grid, "second.png") >= 0);
    spin (200);
    assert_cmpint (position_of (grid, "notes.txt"), CompareOperator.EQ, -1);
    // Pictures without a thumbnail are handed to the thumbnailer
    assert_cmpint (AtomicInt.get (ref FakeThumbnailer.queued), CompareOperator.GE, 2);

    background.set_string ("picture-uri-dark", "file:///stale");
    grid.activate ((uint) position_of (grid, "first.png"));
    assert_cmpstr (background.get_string ("picture-uri"), CompareOperator.EQ, first.get_uri ());
    assert_cmpstr (background.get_string ("picture-uri-dark"), CompareOperator.EQ, "");

    var mode = (Gtk.ComboBoxText) find_all (view, typeof (Gtk.ComboBoxText))[0];
    mode.active_id = "centered";
    assert_cmpstr (background.get_string ("picture-options"), CompareOperator.EQ, "centered");

    // A plain colour turns the picture off; a picture turns it back on
    var color = (Gtk.ColorDialogButton) find_all (view, typeof (Gtk.ColorDialogButton))[0];
    color.rgba = { 1.0f, 0.0f, 0.0f, 1.0f };
    assert_cmpstr (background.get_string ("picture-options"), CompareOperator.EQ, "none");
    assert_cmpstr (background.get_string ("primary-color"), CompareOperator.EQ, "rgb(255,0,0)");
    assert_false (mode.sensitive);
    grid.activate ((uint) position_of (grid, "second.png"));
    assert_cmpstr (background.get_string ("picture-options"), CompareOperator.EQ, "centered");
    assert_cmpstr (background.get_string ("picture-uri"), CompareOperator.EQ, second.get_uri ());
    assert_true (mode.sensitive);

    // Removing is only done for good once the panel is left
    var container = (PantheonShell.WallpaperContainer) grid.model.get_item (position_of (grid, "first.png"));
    container.trash ();
    assert_cmpint (position_of (grid, "first.png"), CompareOperator.EQ, -1);
    assert_true (first.query_exists ());
    plug.hidden ();
    wait_until (() => !first.query_exists ());
}

void test_import () {
    var view = (PantheonShell.Wallpaper) page ("wallpaper");
    var grid = (Gtk.GridView) find_all (view, typeof (Gtk.GridView))[0];
    var files = new ListStore (typeof (File));
    files.append (picture (Environment.get_home_dir (), "imported.png"));
    // Anything already among the wallpapers is left as it is
    files.append (picture (PantheonShell.WallpaperOperation.get_local_bg_directory (), "kept.png"));
    view.import_wallpapers (files);
    wait_until (() => position_of (grid, "imported.png") >= 0);
}

int main (string[] args) {
    if (Environment.find_program_in_path ("dbus-daemon") == null) {
        return 77;
    }

    var area = args.length > 1 ? args[1] : "pages";
    string home;
    try {
        home = DirUtils.make_tmp ("desktop-test-XXXXXX");
    } catch (Error e) {
        error (e.message);
    }

    // Wallpapers and the trash live under here; nothing of the person's is touched
    Environment.set_variable ("HOME", home, true);
    Environment.set_variable ("XDG_DATA_HOME", Path.build_filename (home, "data"), true);
    Environment.set_variable ("XDG_CACHE_HOME", Path.build_filename (home, "cache"), true);
    Environment.set_variable ("XDG_CONFIG_HOME", Path.build_filename (home, "config"), true);

    var display = Environment.get_variable ("DISPLAY"); // up () unsets it
    var bus = new TestDBus (TestDBusFlags.NONE);
    bus.up ();
    if (display != null) {
        Environment.set_variable ("DISPLAY", display, true);
    }

    Environment.set_variable ("DBUS_SYSTEM_BUS_ADDRESS", bus.get_bus_address (), true);
    Test.init (ref args);
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);
    if (!Gtk.init_check ()) {
        bus.stop ();
        return 77;
    }

    start_fake_thumbnailer ();

    // The pages size their previews from the application's window
    var app = new Gtk.Application ("com.oculusdesktop.settings.desktop.Test", ApplicationFlags.NON_UNIQUE);
    try {
        app.register ();
    } catch (Error e) {
        error (e.message);
    }

    GLib.Application.set_default (app);
    Adw.init ();
    var window = new Gtk.ApplicationWindow (app) { default_width = 900, default_height = 700 };
    window.present ();
    wait_until (() => app.active_window != null && window.get_mapped ());
    plug = new PantheonShell.Plug ();
    panel = plug.get_widget ();
    window.child = panel;
    spin (200);

    if (area == "pages") {
        Test.add_func ("/pages/search", test_search);
        Test.add_func ("/pages/appearance", test_appearance);
        Test.add_func ("/pages/dock", test_dock);
        Test.add_func ("/pages/applications", test_applications);
        Test.add_func ("/pages/multitasking", test_multitasking);
        Test.add_func ("/pages/text", test_text);
    } else {
        Test.add_func ("/wallpaper/files", test_wallpaper_files);
        Test.add_func ("/wallpaper/choose-and-remove", test_choose_and_remove);
        Test.add_func ("/wallpaper/import", test_import);
    }

    var result = Test.run ();
    Process.exit (result); // disposing of the TestDBus would wait half a minute
}
