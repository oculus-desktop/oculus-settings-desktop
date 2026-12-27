/*
* Copyright 2018–2021 elementary, Inc. (https://elementary.io)
*
* This program is free software; you can redistribute it and/or
* modify it under the terms of the GNU General Public
* License as published by the Free Software Foundation; either
* version 3 of the License, or (at your option) any later version.
*
* This program is distributed in the hope that it will be useful,
* but WITHOUT ANY WARRANTY; without even the implied warranty of
* MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
* General Public License for more details.
*
* You should have received a copy of the GNU General Public
* License along with this program; if not, write to the
* Free Software Foundation, Inc., 51 Franklin Street, Fifth Floor,
* Boston, MA 02110-1301 USA
*
*/

public class PantheonShell.Appearance : Switchboard.SettingsPage {
    private enum AccentColor {
        NO_PREFERENCE,
        RED,
        ORANGE,
        YELLOW,
        GREEN,
        MINT,
        BLUE,
        PURPLE,
        PINK,
        BROWN,
        GRAY,
        LATTE;

        public string to_string () {
            switch (this) {
                case RED:
                    return "red";
                case ORANGE:
                    return "orange";
                case YELLOW:
                    return "yellow";
                case GREEN:
                    return "green";
                case MINT:
                    return "mint";
                case BLUE:
                    return "blue";
                case PURPLE:
                    return "purple";
                case PINK:
                    return "pink";
                case BROWN:
                    return "brown";
                case GRAY:
                    return "gray";
                case LATTE:
                    return "latte";
                default:
                    return "automatic";
            }
        }
    }

    public Appearance () {
        Object (
            title: _("Appearance"),
            description : _("Apps may follow these preferences, but can choose their own accents or style."),
            icon: new ThemedIcon ("preferences-desktop-theme"),
            show_end_title_buttons: true
        );
    }

    construct {
        var default_preview = new DesktopPreview ("default");

        var prefer_default_radio = new Gtk.CheckButton () {
            action_name = "desktop-appearance.color-scheme",
            action_target = new Variant.string ("no-preference")
        };
        prefer_default_radio.add_css_class ("image-button");

        var prefer_default_grid = new Gtk.Grid ();
        prefer_default_grid.attach (default_preview, 0, 0);
        prefer_default_grid.attach (new Gtk.Label (_("Default")), 0, 1);
        prefer_default_grid.set_parent (prefer_default_radio);

        var dark_preview = new DesktopPreview ("dark");

        var prefer_dark_radio = new Gtk.CheckButton () {
            action_name = "desktop-appearance.color-scheme",
            action_target = new Variant.string ("prefer-dark"),
            group = prefer_default_radio
        };
        prefer_dark_radio.add_css_class ("image-button");

        var prefer_dark_grid = new Gtk.Grid ();
        prefer_dark_grid.attach (dark_preview, 0, 0);
        prefer_dark_grid.attach (new Gtk.Label (_("Dark")), 0, 1);
        prefer_dark_grid.set_parent (prefer_dark_radio);

        var prefer_style_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 12);
        prefer_style_box.append (prefer_default_radio);
        prefer_style_box.append (prefer_dark_radio);

        var dim_switch = new Granite.SwitchModelButton (_("Dim Wallpaper With Dark Style")) {
            margin_top = 18
        };

        var schedule_disabled_radio = new Gtk.CheckButton.with_label (_("Disabled")) {
            action_name = "desktop-appearance.prefer-dark-schedule",
            action_target = new Variant.string ("disabled"),
            margin_bottom = 3
        };

        var schedule_sunset_radio = new Gtk.CheckButton.with_label (
            _("Sunset to Sunrise")
        ) {
            action_name = "desktop-appearance.prefer-dark-schedule",
            action_target = new Variant.string ("sunset-to-sunrise"),
            group = schedule_disabled_radio
        };

        var from_label = new Gtk.Label (_("From:"));

        var from_time = new Granite.TimePicker () {
            hexpand = true,
            margin_end = 6
        };

        var to_label = new Gtk.Label (_("To:"));

        var to_time = new Granite.TimePicker () {
            hexpand = true
        };

        var schedule_manual_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
        schedule_manual_box.append (from_label);
        schedule_manual_box.append (from_time);
        schedule_manual_box.append (to_label);
        schedule_manual_box.append (to_time);

        var schedule_manual_radio = new Gtk.CheckButton () {
            action_name = "desktop-appearance.prefer-dark-schedule",
            action_target = new Variant.string ("manual"),
            child = schedule_manual_box,
            group = schedule_disabled_radio
        };

        var schedule_box = new Gtk.Box (VERTICAL, 3) {
            accessible_role = LIST
        };
        schedule_box.append (schedule_disabled_radio);
        schedule_box.append (schedule_sunset_radio);
        schedule_box.append (schedule_manual_radio);

        var schedule_label = new Granite.HeaderLabel (_("Schedule")) {
            mnemonic_widget = schedule_box
        };

        var grid = new Gtk.Grid () {
            row_spacing = 6
        };
        grid.attach (prefer_style_box, 0, 2, 2);
        grid.attach (dim_switch, 0, 3, 2);
        grid.attach (schedule_label, 0, 4, 2);
        grid.attach (schedule_box, 0, 5, 2);

        var settings = new GLib.Settings ("io.elementary.settings-daemon.prefers-color-scheme");

        from_time.time = double_date_time (settings.get_double ("prefer-dark-schedule-from"));
        from_time.time_changed.connect (() => {
            settings.set_double ("prefer-dark-schedule-from", date_time_double (from_time.time));
        });
        to_time.time = double_date_time (settings.get_double ("prefer-dark-schedule-to"));
        to_time.time_changed.connect (() => {
            settings.set_double ("prefer-dark-schedule-to", date_time_double (to_time.time));
        });

        schedule_manual_radio.bind_property ("active", schedule_manual_box, "sensitive", BindingFlags.SYNC_CREATE);

        var interface_settings_daemon = new GLib.Settings ("io.elementary.settings-daemon.interface");
        // Absent with an older settings daemon, which then has nothing to choose
        var has_themes = interface_settings_daemon.settings_schema.has_key ("theme");
        if (has_themes) {
            // The previews below are drawn in the theme picked here, so there is one set of them
            var theme_box = new Gtk.Box (HORIZONTAL, 0) {
                halign = CENTER,
                margin_bottom = 12
            };
            theme_box.add_css_class ("linked");
            theme_box.append (create_theme_button ("watson", "Watson"));
            theme_box.append (create_theme_button ("stained-glass", _("Stained Glass")));
            if (offers_theme (interface_settings_daemon, "tokyo")) {
                theme_box.append (create_theme_button ("tokyo", _("Tokyo")));
            }
            theme_box.update_property_value ({LABEL}, {_("Theme")});

            grid.attach (theme_box, 0, 1, 2);
        }

        var blueberry_button = new PrefersAccentColorButton (AccentColor.BLUE);
        blueberry_button.tooltip_text = _("Blueberry");

        var mint_button = new PrefersAccentColorButton (AccentColor.MINT);
        mint_button.tooltip_text = _("Mint");

        var lime_button = new PrefersAccentColorButton (AccentColor.GREEN);
        lime_button.tooltip_text = _("Lime");

        var banana_button = new PrefersAccentColorButton (AccentColor.YELLOW);
        banana_button.tooltip_text = _("Banana");

        var orange_button = new PrefersAccentColorButton (AccentColor.ORANGE);
        orange_button.tooltip_text = _("Orange");

        var strawberry_button = new PrefersAccentColorButton (AccentColor.RED);
        strawberry_button.tooltip_text = _("Strawberry");

        var bubblegum_button = new PrefersAccentColorButton (AccentColor.PINK);
        bubblegum_button.tooltip_text = _("Bubblegum");

        var grape_button = new PrefersAccentColorButton (AccentColor.PURPLE);
        grape_button.tooltip_text = _("Grape");

        var cocoa_button = new PrefersAccentColorButton (AccentColor.BROWN);
        cocoa_button.tooltip_text = _("Cocoa");

        var slate_button = new PrefersAccentColorButton (AccentColor.GRAY);
        slate_button.tooltip_text = _("Slate");

        var latte_button = new PrefersAccentColorButton (AccentColor.LATTE);
        latte_button.tooltip_text = _("Latte");

        var auto_button = new PrefersAccentColorButton (AccentColor.NO_PREFERENCE);
        auto_button.tooltip_text = _("Automatic based on wallpaper");

        var accent_box = new Gtk.Box (HORIZONTAL, 6) {
            accessible_role = Gtk.AccessibleRole.LIST
        };
        accent_box.append (blueberry_button);
        accent_box.append (mint_button);
        accent_box.append (lime_button);
        accent_box.append (banana_button);
        accent_box.append (orange_button);
        accent_box.append (strawberry_button);
        accent_box.append (bubblegum_button);
        accent_box.append (grape_button);
        accent_box.append (cocoa_button);
        accent_box.append (slate_button);
        accent_box.append (latte_button);
        accent_box.append (auto_button);

        var accent_label = new Granite.HeaderLabel (_("Accent Color")) {
            margin_top = 18,
            mnemonic_widget = accent_box
        };

        grid.attach (accent_label, 0, 8, 2);
        grid.attach (accent_box, 0, 9, 2);

        var animations_switch = new Granite.SwitchModelButton (_("Reduce Motion")) {
            description = _("Disable animations in the window manager and some other interface elements.")
        };

        var scrollbar_switch = new Granite.SwitchModelButton (_("Always Show Scrollbars")) {
            description = _("Scrollbars will take up space, even when not in use.")
        };

        var a11y_box = new Gtk.ListBox () {
            margin_top = 18,
            show_separators = true
        };
        a11y_box.add_css_class (Granite.CssClass.CARD);
        a11y_box.append (new Granite.ListItem () { child = animations_switch });
        a11y_box.append (new Granite.ListItem () { child = scrollbar_switch });

        grid.attach (a11y_box, 0, 10, 2);
        grid.attach (create_window_controls_row (), 0, 11, 2);

        child = grid;
        add_css_class ("appearance-view");

        var interface_settings = new GLib.Settings ("org.gnome.desktop.interface");
        interface_settings.bind ("overlay-scrolling", scrollbar_switch, "active", INVERT_BOOLEAN);

        var a11y_settings = new GLib.Settings ("io.elementary.settings-daemon.a11y");
        a11y_settings.bind_with_mapping (
            "reduced-motion", animations_switch, "active", DEFAULT,
            reduced_motion_get_mapping, reduced_motion_set_mapping, null, null
        );

        var background_settings = new GLib.Settings ("io.elementary.desktop.background");
        background_settings.bind ("dim-wallpaper-in-dark-style", dim_switch, "active", DEFAULT);

        var accent_color_action = interface_settings_daemon.create_action ("accent-color");
        var color_scheme_action = settings.create_action ("color-scheme");
        var prefer_dark_action = settings.create_action ("prefer-dark-schedule");

        var action_group = new SimpleActionGroup ();
        action_group.add_action (accent_color_action);
        action_group.add_action (color_scheme_action);
        action_group.add_action (prefer_dark_action);
        if (has_themes) {
            action_group.add_action (interface_settings_daemon.create_action ("theme"));
        }

        insert_action_group ("desktop-appearance", action_group);
    }

    // Whether the settings daemon offers a theme: an older one knows fewer
    private static bool offers_theme (GLib.Settings settings, string theme) {
        var range = settings.settings_schema.get_key ("theme").get_range ();
        string kind;
        Variant values;
        range.get ("(sv)", out kind, out values);
        return kind == "enum" && theme in values.get_strv ();
    }

    // Oculus Desktop: the desktop theme. Downstream only.
    private Gtk.ToggleButton create_theme_button (string theme, string name) {
        return new Gtk.ToggleButton.with_label (name) {
            action_name = "desktop-appearance.theme",
            action_target = new Variant.string (theme),
            width_request = 140
        };
    }

    // Oculus Desktop: window control presets. Downstream only; keep out of upstream patches.
    // Removal condition: drop if upstream switchboard-plug-pantheon-shell offers a button layout setting.
    private const string[] LAYOUT_VALUES = { "close:maximize", "close,minimize,maximize:", ":minimize,maximize,close" };

    private Gtk.Widget create_window_controls_row () {
        var model = new Gtk.StringList (null);
        model.append (_("Close on the left, maximize on the right"));
        model.append (_("Close, minimize and maximize on the left"));
        model.append (_("Minimize, maximize and close on the right"));

        var wm_settings = new GLib.Settings ("org.gnome.desktop.wm.preferences");
        var current = wm_settings.get_string ("button-layout");
        bool is_custom = !(current in LAYOUT_VALUES);
        if (is_custom) {
            model.append (_("Custom (%s)").printf (current));
        }

        var dropdown = new Gtk.DropDown (model, null) {
            valign = CENTER
        };

        var header = new Granite.HeaderLabel (_("Window Controls")) {
            secondary_text = _("Which buttons appear on window titlebars, and where"),
            hexpand = true,
            mnemonic_widget = dropdown
        };

        var box = new Gtk.Box (HORIZONTAL, 12) { margin_top = 12 };
        box.append (header);
        box.append (dropdown);

        uint sync_from_settings () {
            var value = wm_settings.get_string ("button-layout");
            for (uint i = 0; i < LAYOUT_VALUES.length; i++) {
                if (LAYOUT_VALUES[i] == value) {
                    return i;
                }
            }
            return is_custom ? LAYOUT_VALUES.length : 0;
        }

        dropdown.selected = sync_from_settings ();
        dropdown.notify["selected"].connect (() => {
            if (dropdown.selected < LAYOUT_VALUES.length) {
                wm_settings.set_string ("button-layout", LAYOUT_VALUES[dropdown.selected]);
            }
        });
        wm_settings.changed["button-layout"].connect (() => {
            var idx = sync_from_settings ();
            if (dropdown.selected != idx) {
                dropdown.selected = idx;
            }
        });

        return box;
    }

    private static bool reduced_motion_get_mapping (Value value, Variant variant) {
        var val = variant.get_string ();
        value.set_boolean (val == "reduce");
        return true;
    }

    private static Variant reduced_motion_set_mapping (Value value, VariantType expected_type) {
        var val = value.get_boolean () ? "reduce" : "no-preference";
        return new Variant.string (val);
    }

    private class PrefersAccentColorButton : Gtk.CheckButton {
        public AccentColor color { get; construct; }

        public PrefersAccentColorButton (AccentColor color) {
            Object (color: color);
        }

        construct {
            action_target = new Variant.string (color.to_string ());
            action_name = "desktop-appearance.accent-color";

            var css_color = color.to_string ();
            css_color = css_color.replace ("gray", "slate");
            css_color = css_color.replace ("automatic", "auto");

            accessible_role = Gtk.AccessibleRole.RADIO;
            add_css_class (Granite.STYLE_CLASS_COLOR_BUTTON);
            add_css_class (css_color);

            update_property_value (
                {LABEL},
                {_("accent color")}
            );
        }
    }

    private static DateTime double_date_time (double dbl) {
        var hours = (int) dbl;
        var minutes = (int) Math.round ((dbl - hours) * 60);

        var date_time = new DateTime.local (1, 1, 1, hours, minutes, 0.0);

        return date_time;
    }

    private static double date_time_double (DateTime date_time) {
        double time_double = 0;
        time_double += date_time.get_hour ();
        time_double += (double) date_time.get_minute () / 60;

        return time_double;
    }

    private class DesktopPreview : Gtk.Widget {
        private static Settings pantheon_settings;
        private static Settings gnome_settings;
        private Gtk.Picture picture;
        private Settings interface_settings;

        class construct {
            set_css_name ("desktop-preview");
        }

        static construct {
            set_layout_manager_type (typeof (Gtk.BinLayout));

            pantheon_settings = new Settings ("io.elementary.desktop.background");
            gnome_settings = new Settings ("org.gnome.desktop.background");
        }

        public DesktopPreview (string style_class) {
            picture = new Gtk.Picture () {
                content_fit = COVER
            };

            var dock = new Gtk.Box (HORIZONTAL, 0) {
                halign = CENTER,
                valign = END
            };
            dock.add_css_class ("dock");

            // A window with a sidebar and a header bar, the parts a theme changes
            var sidebar = new Gtk.Box (HORIZONTAL, 0);
            sidebar.add_css_class ("sidebar");

            var header = new Gtk.Box (HORIZONTAL, 0);
            header.add_css_class ("header");

            var content = new Gtk.Box (HORIZONTAL, 0) {
                vexpand = true
            };
            content.add_css_class ("content");

            var column = new Gtk.Box (VERTICAL, 0) {
                hexpand = true
            };
            column.append (header);
            column.append (content);

            var window = new Gtk.Box (HORIZONTAL, 0) {
                halign = CENTER,
                valign = CENTER
            };
            window.append (sidebar);
            window.append (column);
            window.add_css_class ("window");

            var shell = new Gtk.Box (HORIZONTAL, 0);
            shell.add_css_class ("shell");

            var overlay = new Gtk.Overlay () {
                child = picture,
                overflow = HIDDEN
            };
            overlay.add_overlay (shell);
            overlay.add_overlay (dock);
            overlay.add_overlay (window);
            overlay.add_css_class (Granite.CssClass.CARD);

            var monitor = Gdk.Display.get_default ().get_monitor_at_surface (
                (((Gtk.Application) Application.get_default ()).active_window).get_surface ()
            );

            var monitor_ratio = (float) monitor.geometry.width / monitor.geometry.height;

            var frame = new Gtk.AspectFrame (0.5f, 0.5f, monitor_ratio, false) {
                child = overlay
            };
            frame.set_parent (this);

            add_css_class (style_class);

            interface_settings = new Settings ("io.elementary.settings-daemon.interface");
            if (interface_settings.settings_schema.has_key ("theme")) {
                interface_settings.changed["theme"].connect (update_theme);
                update_theme ();
            }

            update_picture ();
            gnome_settings.changed.connect (update_picture);

            if (has_css_class ("dark")) {
                update_dim ();
                pantheon_settings.changed.connect (update_dim);
            }
        }

        private void update_theme () {
            var theme = interface_settings.get_string ("theme");
            if (theme == "stained-glass") {
                add_css_class ("glass");
            } else {
                remove_css_class ("glass");
            }

            if (theme == "tokyo") {
                add_css_class ("tokyo");
            } else {
                remove_css_class ("tokyo");
            }
        }

        private void update_dim () {
            if (pantheon_settings.get_boolean ("dim-wallpaper-in-dark-style")) {
                add_css_class ("dim");
            } else {
                remove_css_class ("dim");
            }
        }

        private void update_picture () {
            if (gnome_settings.get_string ("picture-options") == "none") {
                Gdk.RGBA rgba = {};
                rgba.parse (gnome_settings.get_string ("primary-color"));

                var pixbuf = new Gdk.Pixbuf (RGB, false, 8, 500, 500);
                pixbuf.fill (PantheonShell.SolidColorContainer.rgba_to_pixel (rgba));

                picture.paintable = Gdk.Texture.for_pixbuf (pixbuf);
                return;
            }

            if (has_css_class ("dark")) {
                var dark_file = File.new_for_uri (
                    gnome_settings.get_string ("picture-uri-dark")
                );

                if (dark_file.query_exists ()) {
                    picture.file = dark_file;
                    return;
                }
            }

            picture.file = File.new_for_uri (
                gnome_settings.get_string ("picture-uri")
            );
        }

        ~DesktopPreview () {
            get_first_child ().unparent ();
        }
    }
}
