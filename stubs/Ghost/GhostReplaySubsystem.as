// STAND-IN for the game's own Ghost/GhostReplaySubsystem.as - compile-time only (dropped by merge.py; the real
// class and functions are used at runtime, matched by name + signature).
// Used to read the saved best time and to read / copy ghost recordings (never the game's own ghost files).
// Signatures checked against the stock cache.
UCLASS()
class UGhostReplaySubsystem : UScriptWorldSubsystem
{
    // The run being recorded right now (the game records every attempt).
    UPROPERTY()
    FGhostReplayData PendingRecordingData;

    // Exact best time in seconds for a level folder name (e.g. "Gold_racetrack", "ws_1234"), or a negative number if none.
    UFUNCTION()
    float64 GetSavedBestSecondsOrNegative(const FString& LevelName, bool bFlagA, bool bFlagB)
    {
        return -1.0;
    }

    UFUNCTION()
    FString GetSlotTargetLevelInternal(int SlotIndex) const
    {
        return "";
    }

    UFUNCTION()
    FString GetRemoteGhostKeyForCurrentLevel()
    {
        return "";
    }

    UFUNCTION()
    bool ForceLoadGhostSlot(const FString& FilePath, const FString& TargetLevelOverride = "", int SlotIndex = 0)
    {
        return false;
    }

    UFUNCTION()
    int ForceLoadGhostSlotAuto(const FString& FilePath, int SlotIndex = -1)
    {
        return -1;
    }

    UFUNCTION()
    void EnsureSlotCapacity(int Count)
    {
    }

    UFUNCTION()
    void ClearAllReplays()
    {
    }

    void ResetAllReplaySlots(bool bDestroyActiveInstances, bool bPreserveDownloadedFiles = false)
    {
    }

    UFUNCTION()
    bool QueueBestLocalGhostForCurrentLevel(int SlotIndex = 0)
    {
        return false;
    }

    UFUNCTION()
    void RestartAllReplays(bool bAutoPlay)
    {
    }

    UFUNCTION()
    bool IsRecording() const
    {
        return false;
    }

    bool SpawnSlotReplay(int SlotIndex)
    {
        return false;
    }

    FString GetLocalGhostsRootDirectory()
    {
        return "";
    }

    bool EnsureDirectoryExists(const FString& DirectoryPath)
    {
        return false;
    }

    EEasyJsonCompressionFormat DetectCompressionFormatFromPath(const FString& FilePath, FString& BasePath)
    {
        EEasyJsonCompressionFormat F;
        return F;
    }

    FString GetDownloadedGhostDirectory()
    {
        return "";
    }

    TArray<FString> FindAllJsonFilesRecursive(const FString& RootDirectory)
    {
        TArray<FString> R;
        return R;
    }

    bool LoadReplayFromFile(const FString& FilePath, FGhostReplayData& OutData, FString& ResolvedPath, FString& ErrorMessage)
    {
        return false;
    }

    bool SaveReplayDataWithOptionalCompression(const FGhostReplayData& ReplayData, const FString& BasePath, EEasyJsonCompressionFormat TargetFormat)
    {
        return false;
    }
}

UGhostReplaySubsystem GetGhostReplaySubsystem()
{
    return nullptr;
}
