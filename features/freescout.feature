Feature: The FreeScout plugin on the dashboard
  Once the plugin is activated and installed, the sites folders offer the FreeScout builder, each AI folder lists the
  items of its kind the plugin ships, the Plugins page lists the plugin with its settings, and the project rows of
  sites and code folders carry the FREESCOUT menu of conversations once a site of this workspace is connected.

  # Settings lists every plugin that was added; the package and what the plugin ships are on its own page.
  Scenario: Settings lists the plugin, and its own page names its package, what it ships and its settings
    Given I am on "/settings"
     Then I should see "FreeScout"
     When I go to "/settings/plugin/freescout"
     Then I should see "@webship.co/workspace-freescout"
      And I should see "cmd-freescout-project.sh"
      And I should see "freescout-site-builder"
      And I should see "Writes to FreeScout (conversations)"

  Scenario: A sites folder offers the FreeScout builder
    Given I am on "/dev"
     Then "option[value='cmd-freescout-project.sh']" should be attached

  # The AI folders are searched by name: with every plugin on, a folder lists more than one page of items.
  Scenario: The AI Agents folder lists the agents the plugin ships
    Given I am on "/ai-agents?q=freescout-"
     Then I should see "freescout-site-builder"
      And I should see "freescout-tester"
      And I should see "freescout-conversation-worker"

  Scenario: The AI Skills folder lists the skill the plugin ships
    Given I am on "/ai-skills?q=freescout-scenarios"
     Then I should see "freescout-scenarios"

  Scenario: The AI Commands folder lists the command the plugin ships
    Given I am on "/ai-commands?q=freescout-test"
     Then I should see "freescout-test"

  Scenario: The AI Prompts folder lists the prompts the plugin ships
    Given I am on "/ai-prompts?q=freescout-"
     Then I should see "freescout-build-and-test"
      And I should see "freescout-conversation-to-branch"

  # The conversations as work items (@webship.co/workspace-tracker), of a site this workspace builds: the tracker runs
  # the site's tool as a user. The list asks the site again when its View changes. It needs a connected site (its user's
  # password) and a project in the dev folder: CI has none, so it skips this, saying why.
  @needs-setting-freescout-password @needs-setting-freescout-default_scope @needs-project-dev
  Scenario: The conversation list follows its View
    Given I am on "/dev"
     When I click on the element ".act-menu-freescout > button"
      And I click on the element ".act-menu-freescout a[hx-get*='/tracker/list/']"
     Then eventually I should see "All open conversations ·" within 60 seconds
     When I select "My conversations" from "view"
     Then eventually I should see "My conversations ·" within 60 seconds
