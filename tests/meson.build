# The panel's own sources against a private bus, a fake thumbnailer and in-memory settings
test_schemas = custom_target(
    'gschemas.compiled',
    output: 'gschemas.compiled',
    command: [find_program('glib-compile-schemas'), '--targetdir=@OUTDIR@', meson.current_source_dir()],
    build_by_default: false,
)

desktop_test = executable(
    'desktop-test',
    'DesktopTest.vala',
    plug_files,
    config_file,
    plug_resources,
    dependencies: [plug_deps, meson.get_compiler('c').find_library('m')],
    build_by_default: false,
    install: false,
)

foreach area : ['pages', 'wallpaper']
    test(area, desktop_test,
        args: [area],
        depends: test_schemas,
        env: [
            'GSETTINGS_SCHEMA_DIR=' + meson.current_build_dir(),
            'GSETTINGS_BACKEND=memory',
        ],
    )
endforeach
