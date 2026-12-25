/*
 * SPDX-License-Identifier: GPL-2.0-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

/** Where apps are shown: the panel's menu, or the Home Screen on the desktop. */
public class PantheonShell.Applications : Switchboard.SettingsPage {
    public const string SCHEMA = "io.elementary.desktop.wingpanel.applications-menu";

    /** Whether the installed applications menu has a Home Screen. */
    public static bool is_supported () {
        var schema = SettingsSchemaSource.get_default ().lookup (SCHEMA, true);
        return schema != null && schema.has_key ("launcher-style");
    }

    public Applications () {
        Object (
            title: _("Applications"),
            description: _("Choose how your apps are shown when you go to open one."),
            // An older icon theme has only the plain one
            icon: new ThemedIcon.from_names ({ "preferences-desktop-app-grid", "preferences-desktop" }),
            show_end_title_buttons: true
        );
    }

    construct {
        var settings = new Settings (SCHEMA);

        var menu_check = new Gtk.CheckButton ();
        var home_check = new Gtk.CheckButton () {
            group = menu_check
        };

        var style_box = new Gtk.Box (HORIZONTAL, 24);
        style_box.append (style_card (menu_check, false, _("Menu"), _("Opens from the panel")));
        style_box.append (style_card (home_check, true, _("Home Screen"), _("On the desktop, behind windows")));

        var style_group = new Gtk.Box (VERTICAL, 6);
        style_group.append (new Granite.HeaderLabel (_("Show Apps In")));
        style_group.append (style_box);

        bind_radio (settings, "launcher-style", menu_check, "menu");
        bind_radio (settings, "launcher-style", home_check, "home-screen");

        var small = new Gtk.CheckButton.with_label (_("Small"));
        var medium = new Gtk.CheckButton.with_label (_("Default")) { group = small };
        var large = new Gtk.CheckButton.with_label (_("Large")) { group = small };
        bind_size (settings, small, 64);
        bind_size (settings, medium, 96);
        bind_size (settings, large, 128);

        var size_group = radio_group (_("Icon Size"), { small, medium, large });

        var primary = new Gtk.CheckButton.with_label (_("Primary display"));
        var all = new Gtk.CheckButton.with_label (_("All displays")) { group = primary };
        bind_radio (settings, "home-monitors", primary, "primary");
        bind_radio (settings, "home-monitors", all, "all");

        var monitor_group = radio_group (_("Show On"), { primary, all });

        var columns = new Gtk.Box (HORIZONTAL, 48);
        columns.append (size_group);
        columns.append (monitor_group);

        // Not in an applications menu from before apps could be arranged
        if (SettingsSchemaSource.get_default ().lookup (SCHEMA, true).has_key ("home-sort")) {
            var by_name = new Gtk.CheckButton.with_label (_("Alphabetically"));
            var custom = new Gtk.CheckButton.with_label (_("My own order")) { group = by_name };
            bind_radio (settings, "home-sort", by_name, "name");
            bind_radio (settings, "home-sort", custom, "custom");

            var sort_group = radio_group (_("Arrange Apps"), { by_name, custom });
            var hint = new Gtk.Label (_("Drag apps to move them, or onto each other to make a folder")) {
                xalign = 0,
                wrap = true,
                max_width_chars = 24
            };
            hint.add_css_class (Granite.CssClass.DIM);
            sort_group.append (hint);
            settings.bind_with_mapping (
                "home-sort", hint, "visible", GET,
                (value, variant, user_data) => {
                    value.set_boolean (variant.get_string () == "custom");
                    return true;
                },
                (value, expected_type, user_data) => new Variant.maybe (null, null),
                null, null
            );
            columns.append (sort_group);
        }

        var super_home = new Gtk.CheckButton.with_label (_("Show the Home Screen, press again to restore windows"));
        var super_menu = new Gtk.CheckButton.with_label (_("Open the Applications menu over windows")) { group = super_home };
        bind_radio (settings, "home-super-action", super_home, "home");
        bind_radio (settings, "home-super-action", super_menu, "menu");

        var super_group = radio_group (_("When ⌘ Is Pressed"), { super_home, super_menu });

        var search_switch = new Gtk.Switch ();
        var dim_switch = new Gtk.Switch ();
        var button_switch = new Gtk.Switch ();
        settings.bind ("home-show-search", search_switch, "active", DEFAULT);
        settings.bind ("home-dim-wallpaper", dim_switch, "active", DEFAULT);

        var home_options = new Gtk.Box (VERTICAL, 18);
        home_options.append (columns);
        home_options.append (super_group);
        home_options.append (switch_row (
            search_switch, _("Search field"), _("Typing on the Home Screen searches even when hidden")
        ));
        home_options.append (switch_row (
            dim_switch, _("Dim wallpaper"), _("Makes app names easier to read on bright pictures")
        ));
        home_options.append (switch_row (
            button_switch, _("Applications button in the panel"), _("Keep the menu as a second way in")
        ));

        var box = new Gtk.Box (VERTICAL, 18);
        box.append (style_group);
        box.append (home_options);
        child = box;

        // The menu keys open the popover from the panel button, so the button stays while they do that
        settings.changed["home-keep-panel-button"].connect (() => update_button_switch (settings, button_switch));
        settings.changed["home-super-action"].connect (() => update_button_switch (settings, button_switch));
        update_button_switch (settings, button_switch);
        button_switch.notify["active"].connect (() => {
            if (button_switch.sensitive) {
                settings.set_boolean ("home-keep-panel-button", button_switch.active);
            }
        });

        settings.bind_with_mapping (
            "launcher-style", home_options, "visible", GET,
            (value, variant, user_data) => {
                value.set_boolean (variant.get_string () == "home-screen");
                return true;
            },
            (value, expected_type, user_data) => new Variant.maybe (null, null),
            null, null
        );
    }

    private static void update_button_switch (Settings settings, Gtk.Switch button_switch) {
        var forced = settings.get_string ("home-super-action") == "menu";
        button_switch.sensitive = !forced;
        button_switch.active = forced || settings.get_boolean ("home-keep-panel-button");
    }

    private static void bind_radio (Settings settings, string key, Gtk.CheckButton button, string nick) {
        button.active = settings.get_string (key) == nick;
        button.toggled.connect (() => {
            if (button.active) {
                settings.set_string (key, nick);
            }
        });
        settings.changed[key].connect (() => {
            if (settings.get_string (key) == nick) {
                button.active = true;
            }
        });
    }

    private static void bind_size (Settings settings, Gtk.CheckButton button, int size) {
        button.active = settings.get_int ("home-icon-size") == size;
        button.toggled.connect (() => {
            if (button.active) {
                settings.set_int ("home-icon-size", size);
            }
        });
        settings.changed["home-icon-size"].connect (() => {
            if (settings.get_int ("home-icon-size") == size) {
                button.active = true;
            }
        });
    }

    private static Gtk.Box radio_group (string label, Gtk.CheckButton[] buttons) {
        var group = new Gtk.Box (VERTICAL, 6);
        group.append (new Granite.HeaderLabel (label));
        foreach (unowned var button in buttons) {
            group.append (button);
        }

        return group;
    }

    private static Gtk.Box switch_row (Gtk.Switch toggle, string label, string description) {
        toggle.valign = CENTER;

        var header = new Granite.HeaderLabel (label) {
            mnemonic_widget = toggle,
            secondary_text = description,
            hexpand = true
        };

        var row = new Gtk.Box (HORIZONTAL, 12);
        row.append (header);
        row.append (toggle);
        return row;
    }

    // A small picture of the screen: a menu over it, or icons on it
    private static Gtk.CheckButton style_card (Gtk.CheckButton check, bool home, string label, string description) {
        var preview = new Gtk.DrawingArea () {
            content_width = 220,
            content_height = 136
        };
        preview.set_draw_func ((area, cr, width, height) => {
            cr.set_source_rgb (0.29, 0.40, 0.57);
            cr.paint ();
            cr.set_source_rgba (0, 0, 0, 0.35);
            cr.rectangle (0, 0, width, 8);
            cr.fill ();
            cr.set_source_rgb (0.93, 0.93, 0.93);
            cr.rectangle (70, height - 12, 80, 12);
            cr.fill ();

            if (!home) {
                cr.set_source_rgb (0.98, 0.98, 0.98);
                cr.rectangle (6, 12, 96, 84);
                cr.fill ();
                cr.set_source_rgb (0.47, 0.47, 0.47);
            } else {
                cr.set_source_rgba (1, 1, 1, 0.9);
            }

            for (int row = 0; row < 3; row++) {
                for (int column = 0; column < (home ? 6 : 4); column++) {
                    if (home) {
                        cr.rectangle (40 + column * 26, 30 + row * 28, 16, 16);
                    } else {
                        cr.rectangle (16 + column * 22, 28 + row * 22, 12, 12);
                    }
                }
            }

            cr.fill ();
        });

        var frame = new Gtk.Frame (null) {
            child = preview
        };

        var title = new Gtk.Label (label) {
            xalign = 0
        };

        var subtitle = new Gtk.Label (description) {
            xalign = 0,
            wrap = true,
            max_width_chars = 28
        };
        subtitle.add_css_class (Granite.CssClass.DIM);

        var box = new Gtk.Box (VERTICAL, 6);
        box.append (frame);
        box.append (title);
        box.append (subtitle);

        check.child = box;
        return check;
    }
}
