@site
Feature: The conversations of the help desk
  A first feature of a FreeScout site of the Webship Workspace, placed by the testing setup: a user reads the
  Unassigned folder and a sample conversation's thread, and works a conversation of its own, which goes after the
  scenario. It passes on a site built with --install --add-users --sample-content; add your own features beside it.

  Scenario: A user reads a folder and a sample conversation
    Given I am a logged in user with the "developer" user
    When I open the folder "Unassigned"
    Then the conversation list should show "Exported reports have no date"
    And the conversation list should not show "The release checklist of the site"
    When I open the conversation "The login page does not keep the user name"
    Then the status of the conversation should be "Active"
    And the conversation should show the note "The session cookie is set too late." by "Owner Test"

  Scenario: A user works a conversation of its own
    Given there is a conversation "Webship test site"
    And I am a logged in user with the "developer" user
    When I open the conversation "Webship test site"
    And I add the note "Looked at it" to the conversation
    Then the conversation should show the note "Looked at it" by "Developer Test"
    When I set the status of the conversation to "Closed"
    Then the status of the conversation should be "Closed"
