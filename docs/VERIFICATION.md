# Development snapshot verification — December 7, 2026

This is the latest public development source, not a verified stable release.
The application and test files were copied byte-for-byte from the current
working checkout, including changes newer than its last commit. Original
Git history, private design/evidence archives, user settings, caches and
session scratch were excluded. The GPLv3 license and third-party notices
are included. No live playback or audio configuration was changed.

## Local checks

- Python 3.12.16 / PySide6 6.12.0, offscreen rendering.
- `python tests/run_isolated.py`: 1,407 tests, 19 failures, zero errors.
- `python tests/run_qml.py`: 310 passed, 17 failed, zero skipped.
- `uv build`: source archive and wheel built successfully.
- Fresh Python 3.12 wheel installation outside the checkout: passed.
- Packaged Main.qml and QueueWindow.js, setup help and dependency consistency: passed.
- Source/archive member inspection: no private archive or runtime directories.
- Secret-pattern and detect-secrets scans: one reviewed false positive, a public
  Spotify image identifier in a test fixture. Scans do not prove absence of secrets.

The package metadata still reads 1.0.1; that is inherited from the previous
release, not a new stable-release designation. The historical installer still
targets archived 1.0.1 assets. Use docs/INSTALL.md for source installation.
No new binary release is published from this snapshot.

## Known failures

The Python failures concern accessibility, ambient-entry and navigation/search
contracts. They have not all been classified as stale expectations versus
application defects. Tests remain intact so the failures stay visible.
Do not restore old visuals merely to satisfy source-string assertions.

```text
FAIL: test_active_navigation_and_menu_controls_bridge_assistive_press (test_active_control_accessibility.ActiveControlAccessibilityCharacterizationTests.test_active_navigation_and_menu_controls_bridge_assistive_press)
FAIL: test_active_playback_and_feature_custom_controls_have_equivalent_input (test_active_control_accessibility.ActiveControlAccessibilityCharacterizationTests.test_active_playback_and_feature_custom_controls_have_equivalent_input)
FAIL: test_reachable_custom_controls_expose_visible_focus (test_active_control_accessibility.ActiveControlAccessibilityCharacterizationTests.test_reachable_custom_controls_expose_visible_focus)
FAIL: test_no_role_is_announced_without_a_name (test_active_control_accessibility.PointerOnlyRoutesTests.test_no_role_is_announced_without_a_name)
FAIL: test_active_gallery_uses_shared_entry_at_every_width (test_ambient_entry_contract.AmbientEntryContractTests.test_active_gallery_uses_shared_entry_at_every_width)
FAIL: test_shared_four_corner_control_enters_ambient (test_ambient_entry_contract.AmbientEntryContractTests.test_shared_four_corner_control_enters_ambient)
FAIL: test_the_room_is_the_record_on_gallery_monoliths_contract (test_navigation_flow_contract.AlbumViewCompositionTests.test_the_room_is_the_record_on_gallery_monoliths_contract)
FAIL: test_the_subject_owns_the_room (test_navigation_flow_contract.ArtistPageGrammarTests.test_the_subject_owns_the_room)
FAIL: test_the_credit_only_callers_still_pass_an_empty_path (test_navigation_flow_contract.CreditScopedArtistNavigationTests.test_the_credit_only_callers_still_pass_an_empty_path)
FAIL: test_covered_routes_relinquish_geometry_and_utility_copy_clears_header (test_navigation_flow_contract.NavigationFlowContractTests.test_covered_routes_relinquish_geometry_and_utility_copy_clears_header)
FAIL: test_discover_rewind_and_ampy_are_home_workflows (test_navigation_flow_contract.NavigationFlowContractTests.test_discover_rewind_and_ampy_are_home_workflows)
FAIL: test_escape_search_field_and_global_share_parent_router (test_navigation_flow_contract.NavigationFlowContractTests.test_escape_search_field_and_global_share_parent_router)
FAIL: test_now_playing_title_owns_a_bounded_slot_above_metadata (test_navigation_flow_contract.NavigationFlowContractTests.test_now_playing_title_owns_a_bounded_slot_above_metadata)
FAIL: test_route_requests_always_leave_the_search_room (test_navigation_flow_contract.NavigationFlowContractTests.test_route_requests_always_leave_the_search_room)
FAIL: test_soft_drawer_replaces_header_with_immediate_invisible_activation (test_navigation_flow_contract.NavigationFlowContractTests.test_soft_drawer_replaces_header_with_immediate_invisible_activation)
FAIL: test_reading_rooms_are_named_and_drop_the_sharp_layer (test_navigation_flow_contract.ReadingRoomWashTests.test_reading_rooms_are_named_and_drop_the_sharp_layer)
FAIL: test_add_to_playlist_is_in_the_one_shared_menu (test_navigation_flow_contract.RoomActionsAndPlaylistTests.test_add_to_playlist_is_in_the_one_shared_menu)
FAIL: test_history_plane_follows_the_archive_menu_recipe (test_search_surface_contract.SearchBehaviorVerdictTests.test_history_plane_follows_the_archive_menu_recipe)
FAIL: test_song_rows_share_track_rows_menu (test_search_surface_contract.SearchBehaviorVerdictTests.test_song_rows_share_track_rows_menu)
```

### QML failures

```text
FAIL!  : ampere::LibraryDislikedEntryBehavior::test_album_open_wall_compact_recomposes_inside_the_shelf() Uncaught exception: Cannot read property 'columns' of null
FAIL!  : ampere::LibraryDislikedEntryBehavior::test_album_open_wall_establishes_repeating_scale_hierarchy() 'verify()' returned FALSE. ()
FAIL!  : ampere::LibraryDislikedEntryBehavior::test_artist_monolith_compact_recomposes_inside_the_shelf() Compared values are not the same
FAIL!  : ampere::LibraryDislikedEntryBehavior::test_artist_monolith_establishes_dedicated_image_hierarchy() 'verify()' returned FALSE. ()
FAIL!  : ampere::LibraryDislikedEntryBehavior::test_artist_scroll_reprioritizes_the_new_viewport() 'verify()' returned FALSE. ()
FAIL!  : ampere::LibraryDislikedEntryBehavior::test_artist_varied_measure_repeats_beyond_the_entrance() 'verify()' returned FALSE. ()
FAIL!  : ampere::LibraryDislikedEntryBehavior::test_compact_full_alphabet_stays_above_the_player_boundary() 'verify()' returned FALSE. ()
FAIL!  : ampere::LibraryDislikedEntryBehavior::test_genre_monolith_compact_recomposes_inside_the_shelf() Compared values are not the same
FAIL!  : ampere::LibraryDislikedEntryBehavior::test_genre_mosaic_opens_exact_art_led_detail_and_returns() Compared values are not the same
FAIL!  : ampere::LibraryDislikedEntryBehavior::test_genre_varied_measure_repeats_beyond_the_entrance() 'verify()' returned FALSE. ()
FAIL!  : ampere::LibraryDislikedEntryBehavior::test_low_height_can_scroll_to_the_collection_wall() 'verify()' returned FALSE. ()
FAIL!  : ampere::LibraryDislikedEntryBehavior::test_playlists_room_opens_the_single_sequence_shelves_owner() Compared values are not the same
FAIL!  : ampere::LibraryDislikedEntryBehavior::test_sleeve_stream_keyboard_plays_from_exact_row() 'verify()' returned FALSE. ()
FAIL!  : ampere::LibraryDislikedEntryBehavior::test_song_alphabet_rail_is_sort_aware_and_actionable() 'verify()' returned FALSE. ()
FAIL!  : ampere::LibraryDislikedEntryBehavior::test_song_selected_stage_continues_without_another_hero() Compared values are not the same
FAIL!  : ampere::LibraryDislikedEntryBehavior::test_song_selected_stage_reflows_without_losing_the_lead() 'verify()' returned FALSE. ()
FAIL!  : ampere::RadioGalleryReference::test_radio_queue_focus_reveals_clipped_row() 'Queue row receives active focus' returned FALSE. ()
```

## Limits

The saved GitHub login lacks the workflow permission required to upload active
Actions definitions, and SSH authentication is unavailable. The unchanged CI
definition is preserved at `docs/ci/checks.yml`; move it to
`.github/workflows/checks.yml` once workflow access is available. Hosted checks
are inactive and were not run for this snapshot. Fresh real desktop
services and physical audio have not been reverified locally in this publication
pass. Existing regression issues remain open.
