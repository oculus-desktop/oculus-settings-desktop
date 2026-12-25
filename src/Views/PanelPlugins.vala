/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

/*
 * Panel plugins: which show, in what order, and each one's settings. Software adds and removes them; the "omarchy"
 * command of oculus-panel-omarchy does the work for both.
 */
public class PantheonShell.PanelPlugins : Switchboard.SettingsPage {
    private Gtk.ListBox list;
    private Gtk.Label empty;

    public PanelPlugins () {
        Object (
            title: _("Panel Plugins"),
            icon: new ThemedIcon ("application-x-addon"),
            show_end_title_buttons: true
        );
    }

    public static bool is_supported () {
        return Environment.find_program_in_path ("omarchy") != null;
    }

    construct {
        list = new Gtk.ListBox () { selection_mode = NONE };
        list.add_css_class (Granite.CssClass.CARD);

        empty = new Gtk.Label (_("No panel plugins are added. Add them in Software.")) { wrap = true };

        var software = new Gtk.Button.with_label (_("Open Software")) { halign = START };
        software.clicked.connect (() => {
            try {
                AppInfo.create_from_commandline ("com.oculusdesktop.software", null, NONE).launch (null, null);
            } catch (Error e) {
                warning ("Could not open Software: %s", e.message);
            }
        });

        var box = new Gtk.Box (VERTICAL, 12);
        box.append (empty);
        box.append (list);
        box.append (software);

        child = box;
        map.connect (() => load.begin ());
    }

    private async string run (string[] arguments) throws Error {
        string[] command = { "omarchy", "plugin" };
        foreach (unowned var argument in arguments) {
            command += argument;
        }

        var process = new Subprocess.newv (command, STDOUT_PIPE | STDERR_PIPE);
        string output, errors;
        yield process.communicate_utf8_async (null, null, out output, out errors);
        if (!process.get_successful ()) {
            throw new IOError.FAILED ("%s", errors.strip ());
        }
        return output;
    }

    /* Runs a change and shows the result */
    private async void change (string[] arguments) {
        try {
            yield run (arguments);
        } catch (Error e) {
            warning ("Panel plugins: %s", e.message);
        }
        yield load ();
    }

    private async void load () {
        var plugins = new GenericArray<Json.Object> ();
        try {
            var node = Json.from_string (yield run ({ "list", "--json" }));
            foreach (var element in node.get_array ().get_elements ()) {
                plugins.add (element.get_object ());
            }
        } catch (Error e) {
            warning ("Could not list panel plugins: %s", e.message);
        }

        plugins.sort ((a, b) => (int) (a.get_int_member ("position") - b.get_int_member ("position")));

        list.remove_all ();
        for (uint i = 0; i < plugins.length; i++) {
            list.append (row (plugins[i]));
        }
        list.visible = plugins.length > 0;
        empty.visible = plugins.length == 0;
    }

    private Gtk.Widget row (Json.Object plugin) {
        var id = plugin.get_string_member ("id");
        var name = plugin.get_string_member_with_default ("name", id);

        var label = new Gtk.Label (name) { xalign = 0, hexpand = true, ellipsize = END };

        var box = new Gtk.Box (HORIZONTAL, 6) {
            margin_start = 12,
            margin_end = 12,
            margin_top = 6,
            margin_bottom = 6
        };
        box.append (label);

        if (plugin.get_boolean_member ("in_bar")) {
            var earlier = new Gtk.Button.from_icon_name ("go-up-symbolic") {
                tooltip_text = _("Move toward the start of the panel"),
                valign = CENTER
            };
            earlier.clicked.connect (() => change.begin ({ "move", "--", id, "earlier" }));

            var later = new Gtk.Button.from_icon_name ("go-down-symbolic") {
                tooltip_text = _("Move toward the end of the panel"),
                valign = CENTER
            };
            later.clicked.connect (() => change.begin ({ "move", "--", id, "later" }));

            box.append (earlier);
            box.append (later);
        }

        var enabled = plugin.get_boolean_member ("enabled");
        if (enabled && plugin.get_array_member ("schema").get_length () > 0) {
            var configure = new Gtk.Button.from_icon_name ("preferences-system-symbolic") {
                tooltip_text = _("Settings"),
                valign = CENTER
            };
            configure.clicked.connect (() => show_settings (plugin));
            box.append (configure);
        }

        var toggle = new Gtk.Switch () { active = enabled, valign = CENTER, tooltip_text = _("Show in the panel") };
        toggle.notify["active"].connect (() => {
            change.begin ({ toggle.active ? "enable" : "disable", "--", id });
        });
        box.append (toggle);

        return new Gtk.ListBoxRow () { child = box, activatable = false };
    }

    /* A form made from the plugin's own description of its settings. Unknown kinds are left out. */
    private void show_settings (Json.Object plugin) {
        var id = plugin.get_string_member ("id");
        var settings = plugin.get_object_member ("settings");
        var defaults = plugin.get_object_member ("defaults");
        var changed = new Json.Object ();

        var form = new Gtk.Box (VERTICAL, 12);
        form.append (new Granite.HeaderLabel (plugin.get_string_member_with_default ("name", id)) { size = H2 });
        foreach (var node in plugin.get_array_member ("schema").get_elements ()) {
            if (node.get_node_type () != OBJECT) {
                continue;
            }

            unowned var field = node.get_object ();
            var key = field.get_string_member_with_default ("key", "");
            if (key == "" || key == "id") {
                continue;
            }

            Json.Node? value = settings.has_member (key) ? settings.get_member (key) :
                               defaults.has_member (key) ? defaults.get_member (key) :
                               field.has_member ("defaultValue") ? field.get_member ("defaultValue") : null;
            var control = control_for (field, key, value, changed);
            if (control == null) {
                continue;
            }

            var header = new Granite.HeaderLabel (field.get_string_member_with_default ("label", key)) {
                secondary_text = field.get_string_member_with_default ("description", ""),
                mnemonic_widget = control
            };
            var item = new Gtk.Box (VERTICAL, 3);
            item.append (header);
            item.append (control);
            form.append (item);
        }

        var dialog = new Granite.Dialog () {
            transient_for = (Gtk.Window) get_root (),
            modal = true,
            default_width = 420,
            default_height = 480,
            title = plugin.get_string_member_with_default ("name", id)
        };
        dialog.get_content_area ().append (new Gtk.ScrolledWindow () {
            child = form,
            hscrollbar_policy = NEVER,
            vexpand = true
        });
        dialog.add_button (_("Cancel"), Gtk.ResponseType.CANCEL);
        var save = dialog.add_button (_("Save"), Gtk.ResponseType.ACCEPT);
        save.add_css_class (Granite.CssClass.SUGGESTED);

        dialog.response.connect ((response) => {
            if (response == Gtk.ResponseType.ACCEPT && changed.get_size () > 0) {
                var node = new Json.Node (OBJECT);
                node.set_object (changed);
                change.begin ({ "set", "--", id, Json.to_string (node, false) });
            }
            dialog.destroy ();
        });
        dialog.present ();
    }

    /* Only what the user changes is put in "changed", so defaults stay the plugin's to change */
    private Gtk.Widget? control_for (Json.Object field, string key, Json.Node? value, Json.Object changed) {
        switch (field.get_string_member_with_default ("type", "")) {
            case "boolean":
                var toggle = new Gtk.Switch () {
                    halign = START,
                    active = value != null && value.get_value_type () == typeof (bool) && value.get_boolean ()
                };
                toggle.notify["active"].connect (() => changed.set_boolean_member (key, toggle.active));
                return toggle;

            case "integer":
                var spin = new Gtk.SpinButton.with_range (
                    field.get_int_member_with_default ("min", int32.MIN),
                    field.get_int_member_with_default ("max", int32.MAX),
                    field.get_int_member_with_default ("step", 1)
                ) {
                    halign = START
                };
                if (value != null && value.get_value_type () == typeof (int64)) {
                    spin.value = value.get_int ();
                }
                spin.value_changed.connect (() => changed.set_int_member (key, spin.get_value_as_int ()));
                return spin;

            case "enum":
                if (!field.has_member ("options")) {
                    return null;
                }
                string[] options = {};
                foreach (var option in field.get_array_member ("options").get_elements ()) {
                    if (option.get_value_type () != typeof (string)) {
                        return null;
                    }
                    options += option.get_string ();
                }
                var drop_down = new Gtk.DropDown.from_strings (options) { halign = START };
                for (uint i = 0; i < options.length; i++) {
                    if (value != null && value.get_value_type () == typeof (string) && options[i] == value.get_string ()) {
                        drop_down.selected = i;
                    }
                }
                drop_down.notify["selected"].connect (() => {
                    changed.set_string_member (key, options[drop_down.selected]);
                });
                return drop_down;

            case "string":
            case "path":
                var entry = new Gtk.Entry ();
                if (value != null && value.get_value_type () == typeof (string)) {
                    entry.text = value.get_string ();
                }
                entry.changed.connect (() => changed.set_string_member (key, entry.text));
                return entry;

            default:
                return null;
        }
    }
}
