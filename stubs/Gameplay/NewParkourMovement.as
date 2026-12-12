// STAND-IN for the game's own Gameplay/NewParkourMovement.as - compile-time only (dropped by merge.py; the real
// class is used at runtime, matched by name). Declares only the read-only state checks the Routebook run log uses.
// Names, types and const-ness checked against the stock cache (all non-const, bool / float64, no parameters).
UCLASS()
class UNewParkourMovement : UActorComponent
{
    // The stored extra speed (0..1000): wall speed = 1650 + this. UNVERIFIED type: tested with the Trainer before use.
    UPROPERTY()
    float64 SpeedBoost;

    UFUNCTION()
    bool IsWallRunning() { return false; }

    UFUNCTION()
    bool CanWallRun() { return false; }

    UFUNCTION()
    bool IsCrouchingOrSliding() { return false; }

    UFUNCTION()
    float64 GetCurrentWallRunDirection() { return 0; }
}
