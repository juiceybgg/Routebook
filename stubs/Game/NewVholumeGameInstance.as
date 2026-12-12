// STAND-IN for the game's own Game/NewVholumeGameInstance.as - compile-time only.
// Declares just the members mods use. merge.py drops this module (the stock cache already
// has the real one); mod references resolve to the real class/members by name at load.
// Names, types and const-ness must match the real class exactly (checked against the stock cache).

UCLASS()
class UNewVholumeGameInstance : UVholumeGameInstance
{
    // Written by Game.MapStats::RecordCompletion on every IL completion (racetrack laps included).
    UPROPERTY()
    float64 LastCompletionStatTime;

    UPROPERTY()
    FString LastCompletionStatMap;

    // Final IL time, written by EndTimer just before RecordCompletion.
    UPROPERTY()
    FTimespan LastLevelTimer;

    // True on lap maps (racetrack): the finish trigger calls EndTimer on every lap.
    UPROPERTY()
    bool bIsLapMode;

    // Live IL clock as the HUD shows it.
    UFUNCTION(BlueprintPure)
    FTimespan GetTimer() const { return FTimespan(); }

    UFUNCTION(BlueprintPure)
    bool IsRunClockActive() const { return false; }

    UFUNCTION()
    void PauseTimer() {}

    UFUNCTION()
    void ResumeTimer() {}

    // Ghost camera (the game's ghost POV / spectate mode). GhostIndex = index in the active replays (-1 = pick).
    UFUNCTION()
    void GhostSeePOV(int GhostIndex = -1) {}

    UFUNCTION()
    void StopGhostPOV(bool bFlowStart = true) {}

    UFUNCTION()
    bool IsInGhostReplayPOV() const { return false; }

    UFUNCTION()
    void GhostSeekPOVToTime(float64 TimeSeconds) {}

    UFUNCTION()
    float64 GetGhostPOVCurrentTime() const { return 0; }

    UFUNCTION()
    float64 GetGhostPOVTotalDuration() const { return 0; }

    // Remote player POV (the game's own spectate camera; local only).
    UFUNCTION()
    void SpectateRemotePlayer(ANewParkourCharacter Target) {}

    UFUNCTION()
    void StopSpectatorPOV(bool bFlowStart) {}

    // Ends the game's campaign (full-game) run, if one is armed.
    UFUNCTION()
    void ResetCampaignRun() {}

    // Lobby (host): the name shown in the lobby browser.
    UFUNCTION()
    void SetLobbyDisplayName(FString NewName) {}

}
