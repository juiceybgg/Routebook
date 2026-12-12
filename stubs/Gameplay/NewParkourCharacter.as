// STAND-IN for the game's own Gameplay/NewParkourCharacter.as - compile-time only (dropped by merge.py; the real
// class is used at runtime, matched by name). Declares only the few calls the mods use.
UCLASS()
class ANewParkourCharacter : ACharacter
{
    // The game's own pause (halts the IL timer and the world), without opening the pause menu.
    UFUNCTION()
    void PauseGameInternal() {}

    UFUNCTION()
    void ResumeGameInternal() {}

    UFUNCTION()
    bool IsGamePaused() { return false; }

    // The game's own "back to the start" for a new run: clears the finished state, resets the timer and lap
    // count (what racetrack's loop does after every lap).
    UFUNCTION()
    void BeginNewRunFromStart() {}

    // The cut second character ("Roberta"). The game forces it false in CheckForRobertaMode on every
    // spawn; a mod can set it back on. Plain UPROPERTY bool, same flags as the real one.
    UPROPERTY()
    bool RobertaMode;

    // Chat from this player (client -> host -> everyone). VHOLUME Ranked: a player's own record at match start.
    UFUNCTION()
    void SendChatMessage(FString Message, EChatMessageType Type, FString BubbleOverride) {}
}
