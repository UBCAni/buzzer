const messages = {
  name_taken: 'This name is already in use.',
  invalid_name: 'Names must be between 1 and 32 characters.',
  no_such_team: 'That team no longer exists.',
  team_exists: 'That team already exists.',
  no_such_player: 'That player has already left.',
  kicked: 'You were removed from the game.',
  team_removed: 'Your team was removed from the game.',
  timeout: 'Could not reach the server. Please try again.'
}

/**
 * Turns an error reason from the server into something to show the user.
 */
export function describe (reason) {
  const key = reason instanceof Error ? reason.message : reason
  return messages[key] ?? 'Something went wrong. Please try again.'
}
