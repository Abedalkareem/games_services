package com.abedalkareem.games_services.models

enum class Method {
  Unlock, Increment, SetSteps, SubmitScore, ShowLeaderboards, ShowAchievements,
  LoadAchievements, SignIn, GetAuthCode, GetPlayerHiResImage, GetPlayerScore,
  GetPlayerScoreObject, SaveGame, LoadGame, ShowSavedGames, GetSavedGames,
  DeleteGame, LoadLeaderboardScores, GetFriendsAccessStatus, LoadFriends,
  ViewPlayerProfile, SearchForPlayer
}

fun Method.value(): String {
  return "$this".lowercase()
}

fun methodsFrom(string: String): Method? {
  return Method.entries.firstOrNull { it.value() == string.lowercase() }
}
