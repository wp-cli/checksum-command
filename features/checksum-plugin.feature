Feature: Validate checksums for WordPress plugins

  Scenario: Verify plugin checksums
    Given a WP install

    When I run `wp plugin install duplicate-post --version=3.2.1`
    Then STDOUT should not be empty
    And STDERR should be empty

    When I run `wp plugin verify-checksums duplicate-post`
    Then STDOUT should be:
      """
      Success: Verified 1 of 1 plugins.
      """

    When I run `wp plugin verify-checksums duplicate-post --format=json --version=3.2.1`
    Then STDOUT should be:
      """
      Success: Verified 1 of 1 plugins.
      """
    And STDERR should be empty

  Scenario: Modified plugin doesn't verify
    Given a WP install

    When I run `wp plugin install duplicate-post --version=3.2.1`
    Then STDOUT should not be empty
    And STDERR should be empty

    Given "Duplicate Post" replaced with "Different Name" in the wp-content/plugins/duplicate-post/duplicate-post.php file

    When I try `wp plugin verify-checksums duplicate-post --format=json`
    Then STDOUT should contain:
      """
      "plugin_name":"duplicate-post","file":"duplicate-post.php","message":"Checksum does not match"
      """
    And STDERR should be:
      """
      Error: No plugins verified (1 failed).
      """

    When I run `touch wp-content/plugins/duplicate-post/additional-file.php`
    Then STDERR should be empty

    When I try `wp plugin verify-checksums duplicate-post --format=json`
    Then STDOUT should contain:
      """
      "plugin_name":"duplicate-post","file":"additional-file.php","message":"File was added"
      """
    And STDERR should be:
      """
      Error: No plugins verified (1 failed).
      """

  Scenario: Downloads the checksums of several plugins at once
    Given a WP install
    And a wp-content/plugins/custom-plugin/custom-plugin.php file:
      """
      <?php
      /**
       * Plugin Name: Custom Plugin
       * Version: 1.0
       */
      """

    When I run `wp plugin install duplicate-post --version=3.2.1`
    And I run `wp plugin install voice-search --version=1.2.0`
    Then STDERR should be empty

    Given "Duplicate Post" replaced with "Different Name" in the wp-content/plugins/duplicate-post/duplicate-post.php file

    When I try `wp plugin verify-checksums duplicate-post voice-search custom-plugin --format=json --debug=checksum`
    Then STDOUT should contain:
      """
      "plugin_name":"duplicate-post","file":"duplicate-post.php","message":"Checksum does not match"
      """
    And STDERR should contain:
      """
      Downloaded the checksums of 2 of 3 plugins in parallel.
      """
    And STDERR should contain:
      """
      Warning: Could not retrieve the checksums for version 1.0 of plugin custom-plugin, skipping.
      """
    And STDERR should contain:
      """
      Error: Only verified 1 of 3 plugins (1 failed, 1 skipped).
      """

  Scenario: Soft changes are only reported in strict mode
    Given a WP install

    When I run `wp plugin install voice-search --version=1.2.0`
    Then STDOUT should not be empty
    And STDERR should be empty

    Given "Voice Search" replaced with "Different Name" in the wp-content/plugins/voice-search/readme.txt file

    When I run `wp plugin verify-checksums voice-search`
    Then STDOUT should be:
      """
      Success: Verified 1 of 1 plugins.
      """
    And STDERR should be empty

    When I try `wp plugin verify-checksums voice-search --strict`
    Then STDOUT should not be empty
    And STDERR should contain:
      """
      Error: No plugins verified (1 failed).
      """

  # WPTouch 4.3.22 contains multiple checksums for some of its files.
  # See https://github.com/wp-cli/checksum-command/issues/24
  Scenario: Multiple checksums for a single file are supported
    Given a WP install

    When I run `wp plugin install wptouch --version=4.3.22`
    Then STDOUT should not be empty
    And STDERR should be empty

    When I run `wp plugin verify-checksums wptouch`
    Then STDOUT should be:
      """
      Success: Verified 1 of 1 plugins.
      """
    And STDERR should be empty

  Scenario: Throws an error if provided with neither plugin names nor the --all flag
    Given a WP install

    When I try `wp plugin verify-checksums`
    Then STDERR should contain:
      """
      You need to specify either one or more plugin slugs to check or use the --all flag to check all plugins.
      """
    And STDOUT should be empty

  Scenario: Ensure a plugin cannot filter itself out of the checks
    Given a WP install
    And these installed and active plugins:
      """
      debug-bar
      rtl-tester
      """
    And a wp-content/mu-plugins/hide-dp-plugin.php file:
      """
      <?php
      /**
       * Plugin Name: Hide Debug Bar plugin
       */

      add_filter(
          'all_plugins',
          function ( $all_plugins ) {
              unset( $all_plugins['debug-bar/debug-bar.php'] );
              return $all_plugins;
          }
      );
      """
    And "Debug Bar" replaced with "Different Name" in the wp-content/plugins/debug-bar/debug-bar.php file

    When I run `wp plugin list --fields=name`
    Then STDOUT should not contain:
      """
      debug-bar
      """

    When I try `wp plugin verify-checksums --all --format=json`
    Then STDOUT should contain:
      """
      "plugin_name":"debug-bar","file":"debug-bar.php","message":"Checksum does not match"
      """

  Scenario: Other plugins are still verified when there is no checksum for hello.php
    Given a WP install
    # The checksums of WordPress releases are cached.
    And an empty cache
    And I run `wp plugin install duplicate-post --version=3.2.1`
    And "Duplicate Post" replaced with "Different Name" in the wp-content/plugins/duplicate-post/duplicate-post.php file
    And that HTTP requests to https://api.wordpress.org/core/checksums/ will respond with:
      """
      HTTP/1.1 200
      Content-Type: application/json

      { "checksums": false }
      """

    When I try `wp plugin verify-checksums --all --format=json`
    Then STDOUT should contain:
      """
      "plugin_name":"duplicate-post","file":"duplicate-post.php","message":"Checksum does not match"
      """
    And STDERR should contain:
      """
      Warning: Couldn't get hello.php checksum from WordPress.org, skipping.
      """
    And STDERR should match /Error: Only verified \d of \d plugins \(1 failed, \d skipped\)\./
    And the return code should be 1

    Given that HTTP requests to https://api.wordpress.org/core/checksums/ will respond with:
      """
      HTTP/1.1 404 Not Found
      Content-Type: text/plain

      Not Found
      """

    When I try `wp plugin verify-checksums --all --format=json`
    Then STDOUT should contain:
      """
      "plugin_name":"duplicate-post","file":"duplicate-post.php","message":"Checksum does not match"
      """
    And STDERR should contain:
      """
      (HTTP code 404)
      """
    And STDERR should contain:
      """
      Warning: Couldn't get hello.php checksum from WordPress.org, skipping.
      """
    And the return code should be 1

  Scenario: Plugin verification is skipped when the --exclude argument is included
    Given a WP install

    When I run `wp plugin delete --all`
    Then STDOUT should contain:
      """
      Success:
      """

    # Ignore plugin's version requirements because we don't actually activate it.
    When I run `wp plugin install akismet --ignore-requirements`
    Then STDOUT should contain:
      """
      Success:
      """

    When I try `wp plugin verify-checksums --all --exclude=akismet`
    Then STDOUT should match /^Success: Verified \d of \d plugins \(\d skipped\)\./

  Scenario: Plugin is verified when the --exclude argument isn't included
    Given a WP install

    When I run `wp plugin delete --all`
    Then STDOUT should contain:
      """
      Success:
      """

    # Ignore plugin's version requirements because we don't actually activate it.
    When I run `wp plugin install akismet --ignore-requirements`
    Then STDOUT should contain:
      """
      Success:
      """

    When I try `wp plugin verify-checksums --all`
    Then STDOUT should match /^Success: Verified \d of \d plugins/

  # Hello Dolly was moved from a single file to a directory in WordPress 6.9
  @less-than-wp-6.9
  Scenario: Verifies Hello Dolly
    Given a WP install

    When I run `wp plugin verify-checksums hello`
    Then STDOUT should contain:
      """
      Verified 1 of 1 plugins.
      """

  Scenario: Verifies plugin directory when main file is missing
    Given a WP install

    When I run `wp plugin install duplicate-post --version=3.2.1`
    Then STDOUT should not be empty
    And STDERR should be empty

    When I run `mv wp-content/plugins/duplicate-post/duplicate-post.php wp-content/plugins/duplicate-post/duplicate-post.php.renamed`
    Then STDERR should be empty

    When I try `wp plugin verify-checksums duplicate-post --version=3.2.1 --format=json`
    Then STDOUT should contain:
      """
      "plugin_name":"duplicate-post","file":"duplicate-post.php.renamed","message":"File was added"
      """
    And STDERR should contain:
      """
      Warning: Plugin duplicate-post main file is missing: duplicate-post/duplicate-post.php
      """
    And STDERR should contain:
      """
      Error: No plugins verified (1 failed).
      """

    When I try `wp plugin verify-checksums --all --format=json`
    Then STDOUT should contain:
      """
      "plugin_name":"duplicate-post"
      """
    And STDERR should contain:
      """
      Warning: Plugin duplicate-post main file is missing: duplicate-post/duplicate-post.php
      """
    And STDERR should contain:
      """
      Warning: Could not determine the version of plugin duplicate-post from its files.
      """

  Scenario: Verify must-use plugin that is a standard plugin moved to mu-plugins
    Given a WP install

    When I run `wp plugin delete --all`

    And I run `wp plugin install duplicate-post --version=3.2.1`
    Then STDOUT should not be empty

    When I run `mv wp-content/plugins/duplicate-post wp-content/mu-plugins/`
    Then STDERR should be empty

    When I try `wp plugin verify-checksums --all`
    Then STDOUT should match /Success: Verified \d of \d plugins/
    And STDERR should not contain:
      """
      duplicate-post
      """

  Scenario: Exclude must-use plugins from verification
    Given a WP install

    When I run `wp plugin install duplicate-post --version=3.2.1`
    Then STDOUT should not be empty

    When I run `mv wp-content/plugins/duplicate-post wp-content/mu-plugins/`
    Then STDERR should be empty

    When I run `wp plugin delete --all`

    And I run `wp plugin verify-checksums --all --exclude-mu-plugins`
    Then STDOUT should contain:
      """
      Plugin already verified.
      """

  Scenario: Modified must-use plugin doesn't verify
    Given a WP install

    When I run `wp plugin install duplicate-post --version=3.2.1`
    Then STDOUT should not be empty

    When I run `mv wp-content/plugins/duplicate-post wp-content/mu-plugins/`
    Then STDERR should be empty

    Given "Duplicate Post" replaced with "Different Name" in the wp-content/mu-plugins/duplicate-post/duplicate-post.php file

    When I try `wp plugin verify-checksums --all --format=json`
    Then STDOUT should contain:
      """
      "plugin_name":"duplicate-post","file":"duplicate-post.php","message":"Checksum does not match"
      """
    And STDERR should match /Error: Only verified \d of \d plugins/

  Scenario: Single-file must-use plugin without checksums shows warning
    Given a WP install
    And a wp-content/mu-plugins/custom-mu-plugin.php file:
      """
      <?php
      /**
       * Plugin Name: Custom MU Plugin
       * Version: 1.0.0
       */
      """

    When I run `wp plugin verify-checksums --all 2>&1`
    Then STDOUT should contain:
      """
      Warning: Must-use plugin 'custom-mu-plugin.php' appears to be a custom file or loader plugin and cannot be verified.
      """
    And STDOUT should match /Success: Verified \d of \d plugins \(\d skipped\)\./

  Scenario: Plugin verification is skipped when the --exclude argument contains spaces
    Given a WP install

    When I run `wp plugin delete --all`
    Then STDOUT should contain:
      """
      Success:
      """

    When I run `wp plugin install akismet --ignore-requirements`
    Then STDOUT should contain:
      """
      Success:
      """

    When I run `wp plugin install duplicate-post --version=3.2.1 --ignore-requirements`
    Then STDOUT should contain:
      """
      Success:
      """

    When I try `wp plugin verify-checksums --all --exclude='akismet, duplicate-post'`
    Then STDOUT should match /^Success: Verified \d of \d plugins \(\d skipped\)\./
