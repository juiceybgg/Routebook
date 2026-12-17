// Routebook: LEADERBOARDS page on the main menu. One card per map with your place and the time to the next bracket.
// Read only: it downloads Steam's public leaderboard pages (at most once an hour unless you press Refresh) and
// keeps the last result in the save slot "VhLbCache2". Nothing is uploaded; no game data is written.

const int VHB_CARDS = 16;      // per page: 4 across, 4 down
const int VHB_AT_ONCE = 4;     // downloads in flight

// Board names in run order (the same lists as the game's main levels and B-sides).
TArray<FString> VhbMain()
{
    FString All = "Gold_racetrack,Demo00_Conapt00,Gold_ConaptProject04,Gold_ConaptProject05,Gold_fastlife02,Gold_ConaptProject06,Gold_ConaptProject08,Gold_ConaptProject09,Demo02_Fastlife00,Demo03_Sewers00,Demo04_Sewers01,Gold_roseau,Gold_dreamland,Gold_LaCiudadBaja,Gold_Mechanisms01,Gold_Mechanisms02,Gold_fastlife00,Gold_test02,Gold_test04,Demo10_Dam,Gold_OpenOffice_00,Demo07_Showers00,Gold_Foire,Gold_joan00,Gold_test00,Gold_test01,Gold_windfans,Gold_OpenOffice_01_alt,Gold_Apogee_00,Gold_Apogee_01,Gold_Apogee_02,Gold_Credits00,vholume_main";
    return String::ParseIntoArray(All, ",", true);
}

TArray<FString> VhbBSide()
{
    FString All = "Gold_Atago,conapt00_inbounds,ConaptProject00,Gold_Conapt05_lightsout,Gold_EasyLife06,Gold_Ozempic_01,Gold_Ozempic_06,Gold_Ozempic_08,Gold_pirouette,Gold_Portokalopita_02,Demo03_Sewers02,Gold_daurade,Gold_tsukuba,Gold_bajareverse,Gold_Mechanisms03,Gold_knopf,afterwork_00,Gold_GironStraat,Gold_dhust_02,Gold_jetboil00,Gold_nightlife,Gold_garbek00,Gold_windpipe,Gold_StreetLife,Gold_StreetLife01,Gold_StreetLife02,Gold_StreetLife03,Gold_fastlife_B,Gold_onlyup,Gold_test07,Gold_test03,vholume_bside";
    return String::ParseIntoArray(All, ",", true);
}

// Your best saved run of a map in exact ms, from the ghost file names (0 = none saved).
int VhbGhostBestMs(FString Level)
{
    UGhostReplaySubsystem GS = GetGhostReplaySubsystem();
    if (GS == nullptr)
        return 0;
    TArray<FString> Files = GS.FindAllJsonFilesRecursive(GS.GetLocalGhostsRootDirectory() + "/" + Level);
    int Best = 0;
    for (int i = 0; i < Files.Num(); i++)
    {
        if (!Files[i].Contains("Ghost_"))
            continue;
        TArray<FString> Parts = String::ParseIntoArray(Files[i], "_", true);
        if (Parts.Num() < 2)
            continue;
        int Ms = String::Conv_StringToInt(Parts[Parts.Num() - 1].Replace(".json", "").Replace(".gz", ""));
        if (Ms > 1000 && (Best == 0 || Ms < Best))
            Best = Ms;
    }
    return Best;
}

UCLASS()
class UVhBoardCache : USaveGame
{
    UPROPERTY()
    FString Stamp;             // UTC date and hour of the last full read
    UPROPERTY()
    int Version = 0;           // 2 = bests taken from ghost files
    UPROPERTY()
    TArray<FString> Names;
    UPROPERTY()
    TArray<FString> Titles;
    UPROPERTY()
    TArray<FString> Ids;
    UPROPERTY()
    TArray<int> Players;
    UPROPERTY()
    TArray<int> Have;          // 1 = this board has been read
    UPROPERTY()
    TArray<int> Rank;          // your place, 0 = not in the top 201
    UPROPERTY()
    TArray<int> Score;         // your time in ms
    UPROPERTY()
    TArray<int> T1;
    UPROPERTY()
    TArray<int> T10;
    UPROPERTY()
    TArray<int> T20;
    UPROPERTY()
    TArray<int> T50;
    UPROPERTY()
    TArray<int> T100;
    UPROPERTY()
    TArray<int> T200;
    UPROPERTY()
    TArray<int> Above;         // time of the player one place above you
    UPROPERTY()
    TArray<FString> Times;     // the board's times in ms, fastest first, comma separated
    UPROPERTY()
    TArray<int> Fresh;         // 1 = your in-game best is better than what Steam's page shows
    UPROPERTY()
    FString Me;                // your Steam id, remembered for when Steam is not signed in
    UPROPERTY()
    TArray<FString> Who;       // Steam ids in place order, lined up with Times
    UPROPERTY()
    TArray<int> WebScore;      // your time as Steam's page last had it (0 = not listed)
    UPROPERTY()
    TArray<int> WebRank;
    UPROPERTY()
    int Filter = 0;            // 0 all, 1 main, 2 B-sides
    UPROPERTY()
    int SortMode = 1;          // 0 run order, 1 closest, 2 best, 3 worst, 4 not ranked
    UPROPERTY()
    int Design = 0;            // theme of the page
    UPROPERTY()
    int Level = 0;             // 0 normal, 2 overdrive
}

const int VHB_DESIGNS = 11;     // Default plus ten themes, each with an Overdrive version

// 0 = Default, then three per theme.
int VhbVariant(int D, int Level)
{
    return D <= 0 ? 0 : (D - 1) * 3 + Level + 1;
}

FString VhbDesignName(int V)
{
    if (V == 1)
        return "Arcade";
    if (V == 3)
        return "Arcade Overdrive";
    if (V == 4)
        return "Blueprint";
    if (V == 6)
        return "Hologram";
    if (V == 7)
        return "Paper";
    if (V == 9)
        return "Confetti";
    if (V == 10)
        return "Scoreboard";
    if (V == 12)
        return "Final Second";
    if (V == 13)
        return "Pit Lane";
    if (V == 15)
        return "Last Lap";
    if (V == 16)
        return "Hazard";
    if (V == 18)
        return "Red Alert";
    if (V == 19)
        return "Chalkboard";
    if (V == 21)
        return "Chalk Storm";
    if (V == 22)
        return "Candy Floss";
    if (V == 24)
        return "Sugar Rush";
    if (V == 25)
        return "Northern Lights";
    if (V == 27)
        return "Cosmos";
    if (V == 28)
        return "Card Table";
    if (V == 30)
        return "Jackpot";
    return "Default";
}

// Role: 0 panel, 1 card, 2 text, 3 dim text, 4 accent, 5 button, 6 gold, 7 edge, 8 text on the panel, 9 dim on the panel, 10 accent on the panel
FLinearColor VhbPal0(int Role)
{
    if (Role == 0)
        return FLinearColor(0.016, 0.018, 0.027, 1);
    if (Role == 1)
        return FLinearColor(0.038, 0.041, 0.053, 1);
    if (Role == 2)
        return FLinearColor(0.908, 0.908, 0.908, 1);
    if (Role == 3)
        return FLinearColor(0.405, 0.415, 0.459, 1);
    if (Role == 4)
        return FLinearColor(1.000, 0.652, 0.066, 1);
    if (Role == 5)
        return FLinearColor(0.038, 0.041, 0.053, 1);
    if (Role == 6)
        return FLinearColor(1.000, 0.767, 0.198, 1);
    if (Role == 7)
        return FLinearColor(0.066, 0.072, 0.089, 1);
    if (Role == 8)
        return FLinearColor(0.908, 0.908, 0.908, 1);
    if (Role == 9)
        return FLinearColor(0.405, 0.415, 0.459, 1);
    return FLinearColor(1.000, 0.652, 0.066, 1);
}

FLinearColor VhbPal1(int Role)
{
    if (Role == 0)
        return FLinearColor(0.004, 0.002, 0.038, 1);
    if (Role == 1)
        return FLinearColor(0.014, 0.008, 0.111, 1);
    if (Role == 2)
        return FLinearColor(1.000, 1.000, 1.000, 1);
    if (Role == 3)
        return FLinearColor(0.344, 0.316, 0.752, 1);
    if (Role == 4)
        return FLinearColor(1.000, 0.797, 0.000, 1);
    if (Role == 5)
        return FLinearColor(0.038, 0.024, 0.243, 1);
    if (Role == 6)
        return FLinearColor(1.000, 0.797, 0.000, 1);
    if (Role == 7)
        return FLinearColor(1.000, 0.043, 0.263, 1);
    if (Role == 8)
        return FLinearColor(1.000, 1.000, 1.000, 1);
    if (Role == 9)
        return FLinearColor(0.344, 0.316, 0.752, 1);
    return FLinearColor(1.000, 0.797, 0.000, 1);
}

FLinearColor VhbPal3(int Role)
{
    if (Role == 0)
        return FLinearColor(0.000, 0.000, 0.007, 1);
    if (Role == 1)
        return FLinearColor(0.007, 0.003, 0.062, 1);
    if (Role == 2)
        return FLinearColor(1.000, 1.000, 1.000, 1);
    if (Role == 3)
        return FLinearColor(0.494, 0.442, 1.000, 1);
    if (Role == 4)
        return FLinearColor(0.037, 1.000, 0.004, 1);
    if (Role == 5)
        return FLinearColor(0.040, 0.008, 0.259, 1);
    if (Role == 6)
        return FLinearColor(1.000, 0.797, 0.000, 1);
    if (Role == 7)
        return FLinearColor(1.000, 0.000, 0.666, 1);
    if (Role == 8)
        return FLinearColor(1.000, 1.000, 1.000, 1);
    if (Role == 9)
        return FLinearColor(0.494, 0.442, 1.000, 1);
    return FLinearColor(0.037, 1.000, 0.004, 1);
}

FLinearColor VhbPal4(int Role)
{
    if (Role == 0)
        return FLinearColor(0.001, 0.040, 0.157, 1);
    if (Role == 1)
        return FLinearColor(0.003, 0.060, 0.216, 1);
    if (Role == 2)
        return FLinearColor(0.828, 0.924, 1.000, 1);
    if (Role == 3)
        return FLinearColor(0.298, 0.517, 0.797, 1);
    if (Role == 4)
        return FLinearColor(0.216, 0.875, 1.000, 1);
    if (Role == 5)
        return FLinearColor(0.007, 0.101, 0.339, 1);
    if (Role == 6)
        return FLinearColor(1.000, 0.789, 0.330, 1);
    if (Role == 7)
        return FLinearColor(0.216, 0.465, 0.812, 1);
    if (Role == 8)
        return FLinearColor(0.828, 0.924, 1.000, 1);
    if (Role == 9)
        return FLinearColor(0.298, 0.517, 0.797, 1);
    return FLinearColor(0.216, 0.875, 1.000, 1);
}

FLinearColor VhbPal6(int Role)
{
    if (Role == 0)
        return FLinearColor(0.000, 0.004, 0.010, 1);
    if (Role == 1)
        return FLinearColor(0.000, 0.017, 0.038, 1);
    if (Role == 2)
        return FLinearColor(0.701, 0.983, 1.000, 1);
    if (Role == 3)
        return FLinearColor(0.122, 0.586, 0.666, 1);
    if (Role == 4)
        return FLinearColor(0.010, 0.924, 1.000, 1);
    if (Role == 5)
        return FLinearColor(0.001, 0.046, 0.094, 1);
    if (Role == 6)
        return FLinearColor(0.344, 1.000, 0.632, 1);
    if (Role == 7)
        return FLinearColor(0.010, 0.924, 1.000, 1);
    if (Role == 8)
        return FLinearColor(0.701, 0.983, 1.000, 1);
    if (Role == 9)
        return FLinearColor(0.122, 0.586, 0.666, 1);
    return FLinearColor(0.010, 0.924, 1.000, 1);
}

FLinearColor VhbPal7(int Role)
{
    if (Role == 0)
        return FLinearColor(0.859, 0.797, 0.680, 1);
    if (Role == 1)
        return FLinearColor(1.000, 0.983, 0.932, 1);
    if (Role == 2)
        return FLinearColor(0.013, 0.010, 0.007, 1);
    if (Role == 3)
        return FLinearColor(0.198, 0.170, 0.133, 1);
    if (Role == 4)
        return FLinearColor(0.586, 0.028, 0.010, 1);
    if (Role == 5)
        return FLinearColor(0.737, 0.666, 0.530, 1);
    if (Role == 6)
        return FLinearColor(0.330, 0.145, 0.000, 1);
    if (Role == 7)
        return FLinearColor(0.605, 0.530, 0.389, 1);
    if (Role == 8)
        return FLinearColor(0.013, 0.010, 0.007, 1);
    if (Role == 9)
        return FLinearColor(0.198, 0.170, 0.133, 1);
    return FLinearColor(0.586, 0.028, 0.010, 1);
}

FLinearColor VhbPal9(int Role)
{
    if (Role == 0)
        return FLinearColor(0.983, 0.908, 1.000, 1);
    if (Role == 1)
        return FLinearColor(1.000, 1.000, 1.000, 1);
    if (Role == 2)
        return FLinearColor(0.019, 0.007, 0.066, 1);
    if (Role == 3)
        return FLinearColor(0.180, 0.139, 0.330, 1);
    if (Role == 4)
        return FLinearColor(0.680, 0.006, 0.216, 1);
    if (Role == 5)
        return FLinearColor(0.867, 0.723, 1.000, 1);
    if (Role == 6)
        return FLinearColor(0.399, 0.145, 0.000, 1);
    if (Role == 7)
        return FLinearColor(0.259, 0.068, 0.694, 1);
    if (Role == 8)
        return FLinearColor(0.019, 0.007, 0.066, 1);
    if (Role == 9)
        return FLinearColor(0.180, 0.139, 0.330, 1);
    return FLinearColor(0.680, 0.006, 0.216, 1);
}

FLinearColor VhbPal10(int Role)
{
    if (Role == 0)
        return FLinearColor(0.000, 0.000, 0.000, 1);
    if (Role == 1)
        return FLinearColor(0.003, 0.003, 0.003, 1);
    if (Role == 2)
        return FLinearColor(1.000, 0.701, 0.359, 1);
    if (Role == 3)
        return FLinearColor(0.389, 0.198, 0.041, 1);
    if (Role == 4)
        return FLinearColor(1.000, 0.344, 0.000, 1);
    if (Role == 5)
        return FLinearColor(0.013, 0.007, 0.001, 1);
    if (Role == 6)
        return FLinearColor(1.000, 0.759, 0.072, 1);
    if (Role == 7)
        return FLinearColor(0.101, 0.043, 0.001, 1);
    if (Role == 8)
        return FLinearColor(1.000, 0.701, 0.359, 1);
    if (Role == 9)
        return FLinearColor(0.389, 0.198, 0.041, 1);
    return FLinearColor(1.000, 0.344, 0.000, 1);
}

FLinearColor VhbPal12(int Role)
{
    if (Role == 0)
        return FLinearColor(0.003, 0.000, 0.000, 1);
    if (Role == 1)
        return FLinearColor(0.011, 0.000, 0.000, 1);
    if (Role == 2)
        return FLinearColor(1.000, 0.782, 0.639, 1);
    if (Role == 3)
        return FLinearColor(0.488, 0.187, 0.145, 1);
    if (Role == 4)
        return FLinearColor(1.000, 0.040, 0.010, 1);
    if (Role == 5)
        return FLinearColor(0.041, 0.001, 0.001, 1);
    if (Role == 6)
        return FLinearColor(1.000, 0.652, 0.041, 1);
    if (Role == 7)
        return FLinearColor(0.259, 0.008, 0.002, 1);
    if (Role == 8)
        return FLinearColor(1.000, 0.782, 0.639, 1);
    if (Role == 9)
        return FLinearColor(0.488, 0.187, 0.145, 1);
    return FLinearColor(1.000, 0.040, 0.010, 1);
}

FLinearColor VhbPal13(int Role)
{
    if (Role == 0)
        return FLinearColor(0.007, 0.007, 0.009, 1);
    if (Role == 1)
        return FLinearColor(0.019, 0.019, 0.024, 1);
    if (Role == 2)
        return FLinearColor(1.000, 1.000, 1.000, 1);
    if (Role == 3)
        return FLinearColor(0.359, 0.359, 0.399, 1);
    if (Role == 4)
        return FLinearColor(1.000, 0.022, 0.022, 1);
    if (Role == 5)
        return FLinearColor(0.033, 0.033, 0.043, 1);
    if (Role == 6)
        return FLinearColor(1.000, 0.652, 0.041, 1);
    if (Role == 7)
        return FLinearColor(0.089, 0.089, 0.111, 1);
    if (Role == 8)
        return FLinearColor(1.000, 1.000, 1.000, 1);
    if (Role == 9)
        return FLinearColor(0.359, 0.359, 0.399, 1);
    return FLinearColor(1.000, 0.022, 0.022, 1);
}

FLinearColor VhbPal15(int Role)
{
    if (Role == 0)
        return FLinearColor(0.005, 0.001, 0.001, 1);
    if (Role == 1)
        return FLinearColor(0.021, 0.003, 0.004, 1);
    if (Role == 2)
        return FLinearColor(1.000, 1.000, 1.000, 1);
    if (Role == 3)
        return FLinearColor(0.659, 0.359, 0.369, 1);
    if (Role == 4)
        return FLinearColor(1.000, 0.867, 0.023, 1);
    if (Role == 5)
        return FLinearColor(0.066, 0.007, 0.008, 1);
    if (Role == 6)
        return FLinearColor(1.000, 0.867, 0.023, 1);
    if (Role == 7)
        return FLinearColor(1.000, 0.022, 0.022, 1);
    if (Role == 8)
        return FLinearColor(1.000, 1.000, 1.000, 1);
    if (Role == 9)
        return FLinearColor(0.659, 0.359, 0.369, 1);
    return FLinearColor(1.000, 0.867, 0.023, 1);
}

FLinearColor VhbPal16(int Role)
{
    if (Role == 0)
        return FLinearColor(0.005, 0.004, 0.002, 1);
    if (Role == 1)
        return FLinearColor(0.015, 0.013, 0.007, 1);
    if (Role == 2)
        return FLinearColor(1.000, 0.941, 0.680, 1);
    if (Role == 3)
        return FLinearColor(0.470, 0.426, 0.212, 1);
    if (Role == 4)
        return FLinearColor(1.000, 0.639, 0.000, 1);
    if (Role == 5)
        return FLinearColor(0.036, 0.029, 0.008, 1);
    if (Role == 6)
        return FLinearColor(1.000, 0.639, 0.000, 1);
    if (Role == 7)
        return FLinearColor(0.145, 0.109, 0.003, 1);
    if (Role == 8)
        return FLinearColor(1.000, 0.941, 0.680, 1);
    if (Role == 9)
        return FLinearColor(0.470, 0.426, 0.212, 1);
    return FLinearColor(1.000, 0.639, 0.000, 1);
}

FLinearColor VhbPal18(int Role)
{
    if (Role == 0)
        return FLinearColor(0.007, 0.000, 0.000, 1);
    if (Role == 1)
        return FLinearColor(0.029, 0.001, 0.001, 1);
    if (Role == 2)
        return FLinearColor(1.000, 0.843, 0.843, 1);
    if (Role == 3)
        return FLinearColor(0.680, 0.280, 0.280, 1);
    if (Role == 4)
        return FLinearColor(1.000, 0.019, 0.019, 1);
    if (Role == 5)
        return FLinearColor(0.087, 0.003, 0.003, 1);
    if (Role == 6)
        return FLinearColor(1.000, 0.639, 0.000, 1);
    if (Role == 7)
        return FLinearColor(0.560, 0.004, 0.004, 1);
    if (Role == 8)
        return FLinearColor(1.000, 0.843, 0.843, 1);
    if (Role == 9)
        return FLinearColor(0.680, 0.280, 0.280, 1);
    return FLinearColor(1.000, 0.019, 0.019, 1);
}

FLinearColor VhbPal19(int Role)
{
    if (Role == 0)
        return FLinearColor(0.013, 0.048, 0.024, 1);
    if (Role == 1)
        return FLinearColor(0.021, 0.070, 0.037, 1);
    if (Role == 2)
        return FLinearColor(0.891, 0.908, 0.843, 1);
    if (Role == 3)
        return FLinearColor(0.399, 0.548, 0.431, 1);
    if (Role == 4)
        return FLinearColor(1.000, 0.875, 0.330, 1);
    if (Role == 5)
        return FLinearColor(0.038, 0.114, 0.062, 1);
    if (Role == 6)
        return FLinearColor(1.000, 0.701, 0.259, 1);
    if (Role == 7)
        return FLinearColor(0.198, 0.082, 0.025, 1);
    if (Role == 8)
        return FLinearColor(0.891, 0.908, 0.843, 1);
    if (Role == 9)
        return FLinearColor(0.399, 0.548, 0.431, 1);
    return FLinearColor(1.000, 0.875, 0.330, 1);
}

FLinearColor VhbPal21(int Role)
{
    if (Role == 0)
        return FLinearColor(0.008, 0.008, 0.013, 1);
    if (Role == 1)
        return FLinearColor(0.017, 0.017, 0.029, 1);
    if (Role == 2)
        return FLinearColor(1.000, 1.000, 1.000, 1);
    if (Role == 3)
        return FLinearColor(0.442, 0.442, 0.560, 1);
    if (Role == 4)
        return FLinearColor(0.280, 0.932, 1.000, 1);
    if (Role == 5)
        return FLinearColor(0.038, 0.038, 0.066, 1);
    if (Role == 6)
        return FLinearColor(1.000, 0.875, 0.330, 1);
    if (Role == 7)
        return FLinearColor(0.359, 0.145, 0.041, 1);
    if (Role == 8)
        return FLinearColor(1.000, 1.000, 1.000, 1);
    if (Role == 9)
        return FLinearColor(0.442, 0.442, 0.560, 1);
    return FLinearColor(0.280, 0.932, 1.000, 1);
}

FLinearColor VhbPal22(int Role)
{
    if (Role == 0)
        return FLinearColor(1.000, 0.774, 0.883, 1);
    if (Role == 1)
        return FLinearColor(1.000, 1.000, 1.000, 1);
    if (Role == 2)
        return FLinearColor(0.066, 0.013, 0.078, 1);
    if (Role == 3)
        return FLinearColor(0.302, 0.164, 0.339, 1);
    if (Role == 4)
        return FLinearColor(0.752, 0.030, 0.259, 1);
    if (Role == 5)
        return FLinearColor(1.000, 0.580, 0.767, 1);
    if (Role == 6)
        return FLinearColor(0.399, 0.122, 0.001, 1);
    if (Role == 7)
        return FLinearColor(0.899, 0.399, 0.639, 1);
    if (Role == 8)
        return FLinearColor(0.066, 0.013, 0.078, 1);
    if (Role == 9)
        return FLinearColor(0.302, 0.164, 0.339, 1);
    return FLinearColor(0.752, 0.030, 0.259, 1);
}

FLinearColor VhbPal24(int Role)
{
    if (Role == 0)
        return FLinearColor(0.701, 0.908, 1.000, 1);
    if (Role == 1)
        return FLinearColor(1.000, 1.000, 1.000, 1);
    if (Role == 2)
        return FLinearColor(0.028, 0.007, 0.106, 1);
    if (Role == 3)
        return FLinearColor(0.160, 0.125, 0.325, 1);
    if (Role == 4)
        return FLinearColor(1.000, 0.024, 0.198, 1);
    if (Role == 5)
        return FLinearColor(1.000, 0.752, 0.875, 1);
    if (Role == 6)
        return FLinearColor(0.330, 0.104, 0.000, 1);
    if (Role == 7)
        return FLinearColor(0.198, 0.041, 1.000, 1);
    if (Role == 8)
        return FLinearColor(0.028, 0.007, 0.106, 1);
    if (Role == 9)
        return FLinearColor(0.160, 0.125, 0.325, 1);
    return FLinearColor(1.000, 0.024, 0.198, 1);
}

FLinearColor VhbPal25(int Role)
{
    if (Role == 0)
        return FLinearColor(0.000, 0.007, 0.012, 1);
    if (Role == 1)
        return FLinearColor(0.001, 0.019, 0.029, 1);
    if (Role == 2)
        return FLinearColor(0.812, 1.000, 0.957, 1);
    if (Role == 3)
        return FLinearColor(0.243, 0.488, 0.465, 1);
    if (Role == 4)
        return FLinearColor(0.072, 1.000, 0.554, 1);
    if (Role == 5)
        return FLinearColor(0.004, 0.041, 0.058, 1);
    if (Role == 6)
        return FLinearColor(1.000, 0.789, 0.330, 1);
    if (Role == 7)
        return FLinearColor(0.010, 0.101, 0.122, 1);
    if (Role == 8)
        return FLinearColor(0.812, 1.000, 0.957, 1);
    if (Role == 9)
        return FLinearColor(0.243, 0.488, 0.465, 1);
    return FLinearColor(0.072, 1.000, 0.554, 1);
}

FLinearColor VhbPal27(int Role)
{
    if (Role == 0)
        return FLinearColor(0.000, 0.000, 0.001, 1);
    if (Role == 1)
        return FLinearColor(0.002, 0.002, 0.017, 1);
    if (Role == 2)
        return FLinearColor(0.891, 0.867, 1.000, 1);
    if (Role == 3)
        return FLinearColor(0.330, 0.293, 0.586, 1);
    if (Role == 4)
        return FLinearColor(1.000, 0.198, 0.752, 1);
    if (Role == 5)
        return FLinearColor(0.008, 0.007, 0.055, 1);
    if (Role == 6)
        return FLinearColor(1.000, 0.789, 0.330, 1);
    if (Role == 7)
        return FLinearColor(0.066, 0.038, 0.259, 1);
    if (Role == 8)
        return FLinearColor(0.891, 0.867, 1.000, 1);
    if (Role == 9)
        return FLinearColor(0.330, 0.293, 0.586, 1);
    return FLinearColor(1.000, 0.198, 0.752, 1);
}

FLinearColor VhbPal28(int Role)
{
    if (Role == 0)
        return FLinearColor(0.002, 0.101, 0.032, 1);
    if (Role == 1)
        return FLinearColor(0.924, 0.875, 0.737, 1);
    if (Role == 2)
        return FLinearColor(0.008, 0.013, 0.008, 1);
    if (Role == 3)
        return FLinearColor(0.151, 0.145, 0.089, 1);
    if (Role == 4)
        return FLinearColor(0.374, 0.013, 0.008, 1);
    if (Role == 5)
        return FLinearColor(0.005, 0.148, 0.049, 1);
    if (Role == 6)
        return FLinearColor(0.259, 0.122, 0.000, 1);
    if (Role == 7)
        return FLinearColor(0.694, 0.476, 0.101, 1);
    if (Role == 8)
        return FLinearColor(0.924, 0.875, 0.737, 1);
    if (Role == 9)
        return FLinearColor(0.405, 0.625, 0.476, 1);
    return FLinearColor(1.000, 0.694, 0.148, 1);
}

FLinearColor VhbPal30(int Role)
{
    if (Role == 0)
        return FLinearColor(0.004, 0.002, 0.020, 1);
    if (Role == 1)
        return FLinearColor(1.000, 0.924, 0.694, 1);
    if (Role == 2)
        return FLinearColor(0.013, 0.006, 0.001, 1);
    if (Role == 3)
        return FLinearColor(0.180, 0.117, 0.038, 1);
    if (Role == 4)
        return FLinearColor(0.459, 0.015, 0.009, 1);
    if (Role == 5)
        return FLinearColor(0.029, 0.018, 0.148, 1);
    if (Role == 6)
        return FLinearColor(0.259, 0.101, 0.000, 1);
    if (Role == 7)
        return FLinearColor(1.000, 0.592, 0.038, 1);
    if (Role == 8)
        return FLinearColor(1.000, 0.899, 0.560, 1);
    if (Role == 9)
        return FLinearColor(0.482, 0.421, 0.694, 1);
    return FLinearColor(1.000, 0.652, 0.041, 1);
}

FLinearColor VhbCol(int V, int Role)
{
    if (V == 1)
        return VhbPal1(Role);
    if (V == 3)
        return VhbPal3(Role);
    if (V == 4)
        return VhbPal4(Role);
    if (V == 6)
        return VhbPal6(Role);
    if (V == 7)
        return VhbPal7(Role);
    if (V == 9)
        return VhbPal9(Role);
    if (V == 10)
        return VhbPal10(Role);
    if (V == 12)
        return VhbPal12(Role);
    if (V == 13)
        return VhbPal13(Role);
    if (V == 15)
        return VhbPal15(Role);
    if (V == 16)
        return VhbPal16(Role);
    if (V == 18)
        return VhbPal18(Role);
    if (V == 19)
        return VhbPal19(Role);
    if (V == 21)
        return VhbPal21(Role);
    if (V == 22)
        return VhbPal22(Role);
    if (V == 24)
        return VhbPal24(Role);
    if (V == 25)
        return VhbPal25(Role);
    if (V == 27)
        return VhbPal27(Role);
    if (V == 28)
        return VhbPal28(Role);
    if (V == 30)
        return VhbPal30(Role);
    return VhbPal0(Role);
}

// Bracket colours on the cards: 0 top 10, 1 top 20, 2 top 50, 3 top 100, 4 top 200, 5 not ranked.
FLinearColor VhbTier(int T)
{
    if (T == 0)
        return FLinearColor(1.0, 0.55, 0.01, 1);
    if (T == 1)
        return FLinearColor(0.42, 0.13, 1.0, 1);
    if (T == 2)
        return FLinearColor(0.02, 0.36, 1.0, 1);
    if (T == 3)
        return FLinearColor(0.04, 0.6, 0.14, 1);
    if (T == 4)
        return FLinearColor(0.45, 0.45, 0.5, 1);
    return FLinearColor(0.13, 0.13, 0.15, 1);
}

int VhbTierOf(int Rank)
{
    if (Rank <= 0)
        return 5;
    if (Rank <= 10)
        return 0;
    if (Rank <= 20)
        return 1;
    if (Rank <= 50)
        return 2;
    return Rank <= 100 ? 3 : 4;
}

UCLASS()
class UVhBoardPage : UUserWidget
{
    UVhBoardCache Cache;
    TMap<FString, int> LocalKnown;   // ghost-file bests already looked up
    UCanvasPanel Root;
    UCanvasPanel Panel;
    UCanvasPanel Detail;
    UCanvasPanel Menu;          // the design drop-down
    UCanvasPanel Tip;           // the popup over the status line
    UButton TipHit;
    TArray<UTextBlock> TipText;
    // the full boards view
    UCanvasPanel Full;
    TArray<UImage> MapMark;
    TArray<UTextBlock> MapText;
    TArray<UTextBlock> FullFilterText;
    TArray<UImage> RowMark;
    TArray<UTextBlock> RowRank;
    TArray<UTextBlock> RowName;
    TArray<UTextBlock> RowTime;
    TArray<UTextBlock> RowGap;
    TArray<FSIK_SteamId> RowIds;
    TArray<int> MapList;        // boards listed on the left
    UTextBlock FullTitle;
    UTextBlock FullSub;
    int FullBoard = -1;
    int FullStart = 1;
    int FullFilter = 0;
    int FullShown = 0;          // rows filled
    int MapPage = 0;
    int DetailMap = -1;
    int64 Asked = 10000;        // id of the newest page request; older answers are ignored
    float NameClock = 0;
    // the points standings
    UCanvasPanel Points;
    TArray<UTextBlock> PointsTabs;
    TArray<UImage> PRowMark;
    TArray<UTextBlock> PRank;
    TArray<UTextBlock> PName;
    TArray<UTextBlock> PScore;
    TArray<UTextBlock> PWins;
    TArray<UTextBlock> PPods;
    TArray<UTextBlock> PTens;
    TArray<UTextBlock> Gain;
    TArray<UTextBlock> GainCut;
    TArray<UTextBlock> GainPts;
    UTextBlock PointsSub;
    UTextBlock YouLine;
    UTextBlock YouCounts;
    bool bDeep = false;            // false = top 10 score, true = down to 200th
    int PointsStart = 0;
    TArray<FString> Who0;          // every player with a place, then their totals
    TArray<int> Sum;
    TArray<int> Firsts;
    TArray<int> Thirds;
    TArray<int> Tenths;
    TArray<int> Standing;          // player numbers, best first
    int MyStanding = -1;           // index into Standing
    TArray<FSIK_SteamId> PIds;
    FSlateFontInfo BaseFont;
    UTextBlock TitleText;
    UTextBlock Status;
    UTextBlock PageText;
    UTextBlock DesignText;
    TArray<UTextBlock> Legend;
    TArray<UTextBlock> FilterText;
    TArray<UTextBlock> SortText;
    TArray<UImage> FilterLine;
    TArray<UImage> SortLine;
    TArray<FString> MainList;
    TArray<FString> BList;
    TArray<UCanvasPanel> Cards;
    TArray<UButton> CardHits;
    TArray<UButton> CardInfo;       // the small "i" on a card: its times
    TArray<UImage> CardStrip;
    TArray<UImage> CardGlow;
    TArray<UTextBlock> CardName;
    TArray<UTextBlock> CardPlace;
    TArray<UTextBlock> CardPercent;
    TArray<UTextBlock> CardBig;
    TArray<UTextBlock> CardSub;
    TArray<UTextBlock> CardFoot;
    TArray<UTextBlock> CardGap;
    TArray<int> CardHot;        // what pulses on this card: 0 nothing, 1 big number, 2 bottom line, 3 gap on the right
    TArray<int> CardStar;       // 1 = a top ten card (the place pulses on the wilder levels)
    TArray<UImage> Rim;         // moving card borders on level 3, four per card
    UTextBlock DetailTitle;
    UTextBlock DetailSub;
    TArray<UTextBlock> DetailA;
    TArray<UTextBlock> DetailB;
    TArray<UTextBlock> DetailC;
    // decoration pieces; Kind decides how one moves (see Animate)
    TArray<UCanvasPanelSlot> BitSlot;
    TArray<UImage> BitImg;
    TArray<int> BitKind;
    TArray<float> BitX;
    TArray<float> BitY;
    TArray<float> BitSpeed;
    TArray<float> BitPhase;
    TArray<int> Order;          // board indices in the order shown
    int Page = 0;
    int NextToAsk = 0;
    int InFlight = 0;
    int Done = 0;
    bool bLoading = false;
    bool bFailed = false;
    bool bBuilt = false;
    int Look = 0;
    int Level = 0;
    float Clockwork = 0;
    float Appear = 0;

    // ---- building ------------------------------------------------------------------------------

    UCanvasPanel Canvas()
    {
        return Cast<UCanvasPanel>(ConstructWidget(TSubclassOf<UWidget>(UCanvasPanel::StaticClass())));
    }

    UImage Rect(UCanvasPanel Into, FLinearColor Color, float X, float Y, float W, float H)
    {
        UImage Img = Cast<UImage>(ConstructWidget(TSubclassOf<UWidget>(UImage::StaticClass())));
        Img.SetColorAndOpacity(Color);
        Img.SetVisibility(ESlateVisibility::HitTestInvisible);
        UCanvasPanelSlot S = Into.AddChildToCanvas(Img);
        S.SetPosition(FVector2D(X, Y));
        S.SetSize(FVector2D(W, H));
        return Img;
    }

    void Frame(UCanvasPanel Into, FLinearColor C, float X, float Y, float W, float H, float Line)
    {
        Rect(Into, C, X, Y, W, Line);
        Rect(Into, C, X, Y + H - Line, W, Line);
        Rect(Into, C, X, Y, Line, H);
        Rect(Into, C, X + W - Line, Y, Line, H);
    }

    UTextBlock Text(UCanvasPanel Into, FString Value, int Size, FLinearColor Color, float X, float Y)
    {
        UTextBlock T = Cast<UTextBlock>(ConstructWidget(TSubclassOf<UWidget>(UTextBlock::StaticClass())));
        FSlateFontInfo Font = BaseFont;
        Font.Size = Size;
        T.SetFont(Font);
        T.SetColorAndOpacity(FSlateColor(Color));
        T.SetVisibility(ESlateVisibility::HitTestInvisible);
        T.SetText(FText::FromString(Value));
        UCanvasPanelSlot S = Into.AddChildToCanvas(T);
        S.SetPosition(FVector2D(X, Y));
        S.SetAutoSize(true);
        return T;
    }

    // Text whose right edge stays at X.
    UTextBlock TextRight(UCanvasPanel Into, int Size, FLinearColor Color, float X, float Y)
    {
        UTextBlock T = Text(Into, "", Size, Color, X, Y);
        UCanvasPanelSlot S = Cast<UCanvasPanelSlot>(T.Slot);
        S.SetAlignment(FVector2D(1, 0));
        return T;
    }

    // An invisible button; what you see is drawn underneath it.
    UButton Button(UCanvasPanel Into, float X, float Y, float W, float H)
    {
        UButton B = Cast<UButton>(ConstructWidget(TSubclassOf<UWidget>(UButton::StaticClass())));
        B.SetBackgroundColor(FLinearColor(0, 0, 0, 0));
        UCanvasPanelSlot S = Into.AddChildToCanvas(B);
        S.SetPosition(FVector2D(X, Y));
        S.SetSize(FVector2D(W, H));
        return B;
    }

    UButton Labelled(UCanvasPanel Into, FString Label, float X, float Y, float W, float H)
    {
        Rect(Into, C(5), X, Y, W, H);
        Rect(Into, C(10), X, Y + H - 3, W, 3);
        FLinearColor Ink = Look == 10 ? C(8) : C(2);
        Text(Into, Label, 14, Ink, X + 18, Y + 13);
        return Button(Into, X, Y, W, H);
    }

    FLinearColor C(int Role)
    {
        return VhbCol(VhbVariant(Look, Level), Role);
    }

    FLinearColor Faded(FLinearColor Color, float Alpha)
    {
        return FLinearColor(Color.R, Color.G, Color.B, Alpha);
    }

    void Say(UTextBlock T, FString Value)
    {
        T.SetText(FText::FromString(Value));
    }

    void Paint(UTextBlock T, FLinearColor Color)
    {
        T.SetColorAndOpacity(FSlateColor(Color));
    }

    void FindFont()
    {
        TArray<UUserWidget> Shown;
        Widget::GetAllWidgetsOfClass(Shown, UUserWidget::StaticClass(), true);
        for (int i = 0; i < Shown.Num(); i++)
        {
            if (Shown[i] == nullptr || Shown[i] == this)
                continue;
            TArray<UWidget> Inner;
            Shown[i].GetAllWidgets(Inner);
            for (int j = 0; j < Inner.Num(); j++)
            {
                UTextBlock T = Cast<UTextBlock>(Inner[j]);
                if (T != nullptr)
                {
                    BaseFont = T.Font;
                    return;
                }
            }
        }
        UTextBlock Fallback = Cast<UTextBlock>(ConstructWidget(TSubclassOf<UWidget>(UTextBlock::StaticClass())));
        BaseFont = Fallback.Font;
    }

    UCanvasPanel Centred()
    {
        UCanvasPanel P = Canvas();
        UCanvasPanelSlot S = Root.AddChildToCanvas(P);
        FAnchors A;
        A.Minimum = FVector2D(0.5, 0.5);
        A.Maximum = FVector2D(0.5, 0.5);
        S.SetAnchors(A);
        S.SetAlignment(FVector2D(0.5, 0.5));
        S.SetPosition(FVector2D(0, 0));
        S.SetSize(FVector2D(1640, 940));
        return P;
    }

    // kinds: 0 twinkle, 1 fall, 2 rise, 3 streak across, 4 sway, 5 shooting, 6 circle, 7 burst, 8 sweep down, 9 chase lamp, 10 slow breathe
    void Bit(int Kind, FLinearColor Color, float X, float Y, float W, float H, float Speed, float Phase)
    {
        UImage Img = Rect(Panel, Color, X, Y, W, H);
        BitImg.Add(Img);
        BitSlot.Add(Cast<UCanvasPanelSlot>(Img.Slot));
        BitKind.Add(Kind);
        BitX.Add(X);
        BitY.Add(Y);
        BitSpeed.Add(Speed);
        BitPhase.Add(Phase);
    }

    // Spread-out positions that are the same every time.
    float Spread(int i, int Step, int Range)
    {
        return float((i * Step) % Range);
    }

    FLinearColor Party(int i)
    {
        int k = i % 5;
        if (k == 0)
            return FLinearColor(1.0, 0.05, 0.25, 1);
        if (k == 1)
            return FLinearColor(1.0, 0.65, 0.0, 1);
        if (k == 2)
            return FLinearColor(0.05, 0.8, 0.2, 1);
        if (k == 3)
            return FLinearColor(0.0, 0.45, 1.0, 1);
        return FLinearColor(0.55, 0.1, 1.0, 1);
    }

    // count pieces of one kind, scattered over the page
    void Scatter(int Kind, int Count, FLinearColor A, FLinearColor B, float W, float H, float Speed, float Alpha)
    {
        for (int i = 0; i < Count; i++)
        {
            float Vary = 0.7 + (i % 5) * 0.15;
            Bit(Kind, Faded(i % 2 == 0 ? A : B, Alpha), Spread(i + Count, 263, 1620), Spread(i + Count, 151, 930), W * Vary, H * Vary, Speed * Vary, i * 0.77);
        }
    }

    void Confetti(int Kind, int Count, float W, float H, float Speed, float Alpha)
    {
        for (int i = 0; i < Count; i++)
        {
            float Vary = 0.7 + (i % 4) * 0.2;
            Bit(Kind, Faded(Party(i), Alpha), Spread(i + 7, 197, 1620), Spread(i + 3, 331, 930), W * Vary, H * Vary, Speed * Vary, i * 1.3);
        }
    }

    void Lamps(int Count, float Y, float Step, float W, float H, FLinearColor A, FLinearColor B, float Speed, bool bParty)
    {
        for (int i = 0; i < Count; i++)
        {
            FLinearColor Col = bParty ? Party(i) : (i % 2 == 0 ? A : B);
            Bit(9, Col, 10 + i * Step, Y, W, H, Speed, float(i));
        }
    }

    void Fireworks(int Bursts, float Speed)
    {
        for (int b = 0; b < Bursts; b++)
        {
            float X = 130 + Spread(b + 1, 431, 1380);
            float Y = 80 + Spread(b + 2, 277, 760);
            for (int k = 0; k < 10; k++)
                Bit(7, Party(b), X, Y, 7, 7, Speed, b * 0.37 + k * 0.001 + (k + 1) * 100.0);
        }
    }

    // What makes each theme more than a colour swap. Drawn behind the cards; level 3 also gets DecorateFront.
    void Decorate()
    {
        int L = Level;
        if (Look == 1)                       // Arcade
        {
            Lamps(42, 6, 39, 14, 6, C(7), C(4), 6 + L * 4, L == 2);
            Lamps(42, 928, 39, 14, 6, C(4), C(7), 6 + L * 4, L == 2);
            if (L >= 1)
                Scatter(2, 30 + L * 20, C(6), C(4), 10, 10, 70 + L * 40, 0.8);
            if (L == 2)
            {
                Confetti(3, 24, 18, 18, 160, 0.7);
                Fireworks(3, 0.55);
            }
        }
        else if (Look == 2)                  // Blueprint
        {
            for (int i = 1; i < 41; i++)
                Rect(Panel, Faded(C(7), 0.1), i * 40, 0, 1, 940);
            for (int i = 1; i < 24; i++)
                Rect(Panel, Faded(C(7), 0.1), 0, i * 40, 1640, 1);
            Frame(Panel, Faded(C(7), 0.7), 12, 12, 1616, 916, 2);
            if (L >= 1)
            {
                Bit(8, Faded(C(4), 0.6), 0, 0, 1640, 3, 90, 0);
                Bit(3, Faded(C(4), 0.45), 0, 0, 3, 940, 140, 0);
                Scatter(0, 40, C(2), C(4), 14, 2, 3, 0.8);
            }
            if (L == 2)
            {
                for (int i = 0; i < 4; i++)
                    Bit(8, Faded(C(4), 0.3), 0, i * 235, 1640, 14, 190, i * 1.0);
                Scatter(2, 50, C(4), C(6), 3, 22, 130, 0.7);
                Scatter(6, 14, C(2), C(4), 9, 9, 1.6, 0.9);
            }
        }
        else if (Look == 3)                  // Paper
        {
            if (L == 0)
            {
                for (int i = 1; i < 26; i++)
                    Rect(Panel, Faded(C(7), 0.45), 0, i * 36, 1640, 1);
                Rect(Panel, Faded(C(4), 0.6), 24, 0, 2, 940);
            }
            else if (L == 1)                 // Comic: halftone dots, thick ink, bursts
            {
                for (int i = 0; i < 260; i++)
                    Rect(Panel, Faded(C(10), 0.22), (i % 26) * 64 + ((i / 26) % 2) * 32, (i / 26) * 96 + 20, 8, 8);
                Frame(Panel, C(7), 0, 0, 1640, 940, 10);
                Fireworks(3, 0.45);
            }
            else                             // Confetti
            {
                Confetti(1, 130, 12, 18, 110, 0.95);
                Fireworks(5, 0.5);
            }
        }
        else if (Look == 4)                  // Scoreboard
        {
            Lamps(68, 112, 24, 6, 6, C(7), C(4), 4 + L * 4, false);
            Bit(3, C(4), 16, 111, 40, 8, 420, 0);
            if (L >= 1)
            {
                Lamps(68, 8, 24, 8, 8, C(4), C(7), 8 + L * 4, false);
                Lamps(68, 924, 24, 8, 8, C(7), C(4), 8 + L * 4, false);
                Bit(3, Faded(C(2), 0.9), 820, 111, 90, 8, 600, 0);
            }
            if (L == 2)
            {
                Fireworks(7, 0.65);
                Scatter(0, 80, C(4), C(6), 8, 8, 4, 0.8);
                Bit(10, Faded(C(4), 0.16), 0, 0, 1640, 940, 3.0, 0);
            }
        }
        else if (Look == 5)                  // Pit Lane
        {
            if (L == 2)
            {
                for (int i = 0; i < 168; i++)
                {
                    int Col = i % 84;
                    bool bLight = (Col + i / 84) % 2 == 0;
                    FLinearColor Sq = bLight ? FLinearColor(0.8, 0.8, 0.8, 1) : FLinearColor(0.01, 0.01, 0.01, 1);
                    Bit(3, Sq, Col * 20, (i / 84) * 10, 20, 10, 90, 0);
                    Bit(3, Sq, Col * 20, 920 + (i / 84) * 10, 20, 10, 140, 0);
                }
            }
            else
            {
                for (int i = 0; i < 82; i++)
                {
                    Rect(Panel, i % 2 == 0 ? FLinearColor(0.8, 0.8, 0.8, 1) : FLinearColor(0.01, 0.01, 0.01, 1), i * 20, 0, 20, 10);
                    Rect(Panel, i % 2 == 0 ? FLinearColor(0.01, 0.01, 0.01, 1) : FLinearColor(0.8, 0.8, 0.8, 1), i * 20, 10, 20, 10);
                }
                Bit(3, Faded(C(4), 0.8), 0, 918, 220, 6, 520, 0);
            }
            if (L >= 1)
                Scatter(3, 36 + L * 30, C(4), C(2), 130, 3, 700 + L * 350, 0.55);
            if (L == 2)
                Scatter(2, 60, C(6), C(7), 5, 5, 220, 0.9);
        }
        else if (Look == 6)                  // Hazard
        {
            for (int i = 0; i < 46; i++)
            {
                Bit(12, C(4), i * 72, 0, 36, 14, 30 + L * 50, 0);
                Bit(12, C(4), i * 72, 926, 36, 14, 30 + L * 50, 0);
            }
            if (L >= 1)
            {
                for (int i = 0; i < 27; i++)
                {
                    Bit(13, C(4), 0, i * 36 - 18, 12, 18, 40 + L * 40, 1);
                    Bit(13, C(4), 1628, i * 36, 12, 18, 40 + L * 40, -1);
                }
                Scatter(1, 30 + L * 30, C(4), C(6), 3, 16, 260, 0.75);
            }
            if (L == 2)
            {
                Bit(10, Faded(C(4), 0.2), 0, 0, 1640, 940, 3.2, 0);
                Lamps(20, 20, 82, 40, 10, C(4), C(2), 5, false);
            }
        }
        else if (Look == 7)                  // Chalkboard
        {
            Frame(Panel, C(7), 0, 0, 1640, 940, 14);
            Scatter(L == 2 ? 6 : (L == 1 ? 0 : 11), 60 + L * 60, C(2), C(4), 3 + L, 3 + L, 1.0 + L, 0.3 + L * 0.2);
            Rect(Panel, Faded(C(2), 0.85), 1180, 914, 70, 8);
            Rect(Panel, Faded(C(4), 0.85), 1268, 914, 54, 8);
            if (L >= 1)
            {
                for (int i = 0; i < 22 + L * 14; i++)
                {
                    float X = 30 + Spread(i + 1, 389, 1560);
                    float Y = 30 + Spread(i + 5, 211, 880);
                    FLinearColor Chalk = Faded(Party(i) * 0.5 + C(2) * 0.5, 0.75);
                    Bit(L == 2 ? 6 : 4, Chalk, X, Y, 26, 4, 0.8, i * 0.9);       // a chalk plus sign
                    Bit(L == 2 ? 6 : 4, Chalk, X + 11, Y - 11, 4, 26, 0.8, i * 0.9);
                }
            }
            if (L == 2)
                Scatter(5, 40, C(2), C(4), 30, 3, 260, 0.6);
        }
        else if (Look == 8)                  // Candy Floss
        {
            for (int i = 0; i < 40 + L * 20; i++)
            {
                float Size = 10 + (i % 4) * (8 + L * 4);
                Bit(2, Faded(i % 2 == 0 ? C(4) : C(7), 0.22 + L * 0.06), 20 + Spread(i + 1, 233, 1590), Spread(i + 1, 97, 940), Size, Size, 14 + i % 5 * 6 + L * 14, i * 1.0);
            }
            if (L >= 1)
                Confetti(1, 50 + (L - 1) * 90, 6, 18, 60 + L * 45, 0.9);
            if (L == 2)
                Fireworks(4, 0.55);
        }
        else if (Look == 9)                  // Northern Lights
        {
            for (int i = 0; i < 24 + L * 8; i++)
            {
                FLinearColor Band = i % 3 == 0 ? C(4) : (i % 3 == 1 ? FLinearColor(0.2, 0.1, 0.9, 1) : FLinearColor(0.02, 0.5, 0.6, 1));
                Bit(4, Faded(Band, 0.07 + L * 0.025), i * (1640 / (24 + L * 8)), 0, 110, 300 + Spread(i + 1, 131, 420), 0.35 + L * 0.4, i * 0.7);
            }
            if (L >= 1)
                Scatter(0, 90 + L * 40, C(2), C(6), 4, 4, 2.5, 0.9);
            if (L == 2)
            {
                Scatter(5, 14, C(2), C(4), 70, 3, 620, 0.85);
                Scatter(6, 20, C(4), C(10), 10, 10, 0.8, 0.8);
            }
        }
        else if (Look == 10)                 // Card Table
        {
            Frame(Panel, C(7), 6, 6, 1628, 928, 5);
            Frame(Panel, Faded(C(7), 0.5), 18, 18, 1604, 904, 2);
            if (L >= 1)
            {
                Lamps(54, 24, 30, 9, 9, C(7), C(2), 5 + L * 3, false);
                Lamps(54, 908, 30, 9, 9, C(2), C(7), 5 + L * 3, false);
                for (int i = 0; i < 26; i++)
                {
                    float X = 30 + Spread(i + 1, 317, 1570);
                    float Y = Spread(i + 2, 199, 930);
                    Bit(2, Faded(i % 2 == 0 ? C(7) : C(4), 0.75), X, Y, 30, 30, 30 + i % 4 * 12, i * 1.0);   // chips
                    Bit(2, Faded(C(2), 0.75), X + 8, Y + 8, 14, 14, 30 + i % 4 * 12, i * 1.0);
                }
            }
            if (L == 2)
            {
                Scatter(1, 110, C(7), C(6), 14, 14, 240, 1.0);
                Fireworks(5, 0.6);
            }
        }
    }

    // A few pieces over the top of everything, level 3 only. They never block clicks.
    void DecorateFront()
    {
        if (Level < 2 || Look == 0)
            return;
        if (Look == 3 || Look == 8)
            Confetti(1, 30, 9, 14, 170, 0.8);
        else if (Look == 5)
            Scatter(3, 14, C(2), C(4), 180, 2, 1600, 0.35);
        else if (Look == 9)
            Scatter(5, 6, C(2), C(4), 110, 2, 800, 0.6);
        else if (Look == 10)
            Scatter(1, 24, C(7), C(6), 12, 12, 320, 0.85);
        else if (Look == 1)
            Scatter(2, 26, C(6), C(4), 7, 7, 190, 0.7);
        else
            Scatter(1, 26, C(4), C(2), 5, 5, 150, 0.6);
    }

    float Fract(float V)
    {
        return V - Math::FloorToInt(V);
    }

    void Animate(float Dt)
    {
        Clockwork += Dt;
        float T = Clockwork;
        for (int i = 0; i < BitSlot.Num(); i++)
        {
            if (BitSlot[i] == nullptr)
                continue;
            int K = BitKind[i];
            float S = BitSpeed[i];
            float Ph = BitPhase[i];
            if (K == 0)
                BitImg[i].SetRenderOpacity(float32(0.5 + 0.5 * Math::Sin(T * S + Ph * 3)));
            else if (K == 1)
                BitSlot[i].SetPosition(FVector2D(BitX[i] + Math::Sin(T * 1.3 + Ph) * 14, ((BitY[i] + T * S) % 970) - 30));
            else if (K == 2)
                BitSlot[i].SetPosition(FVector2D(BitX[i] + Math::Sin(T + Ph) * 14, 940 - ((940 - BitY[i] + T * S) % 970)));
            else if (K == 3)
                BitSlot[i].SetPosition(FVector2D(((BitX[i] + T * S) % 1680) - 40, BitY[i]));
            else if (K == 4)
                BitSlot[i].SetPosition(FVector2D(BitX[i] - 20 + Math::Sin(T * S + Ph) * 60, BitY[i]));
            else if (K == 5)
                BitSlot[i].SetPosition(FVector2D(((BitX[i] + T * S) % 2400) - 300, (BitY[i] + T * S * 0.35) % 940));
            else if (K == 6)
                BitSlot[i].SetPosition(FVector2D(BitX[i] + Math::Cos(T * S + Ph) * 26, BitY[i] + Math::Sin(T * S + Ph) * 26));
            else if (K == 7)
            {
                // Ph carries the burst's start offset and the spoke number (hundreds)
                int Spoke = Math::FloorToInt(Ph / 100.0);
                float F = Fract(T * S + (Ph - Spoke * 100.0));
                float Angle = Spoke * 0.628;
                float Reach = (1.0 - (1.0 - F) * (1.0 - F)) * 95;
                BitSlot[i].SetPosition(FVector2D(BitX[i] + Math::Cos(Angle) * Reach, BitY[i] + Math::Sin(Angle) * Reach + F * F * 30));
                BitImg[i].SetRenderOpacity(float32(1.0 - F));
            }
            else if (K == 8)
                BitSlot[i].SetPosition(FVector2D(BitX[i], (BitY[i] + T * S) % 940));
            else if (K == 9)
                BitImg[i].SetRenderOpacity(float32((Math::FloorToInt(T * S) + Math::FloorToInt(Ph)) % 3 == 0 ? 1.0 : 0.3));
            else if (K == 10)
                BitImg[i].SetRenderOpacity(float32(0.5 + 0.5 * Math::Sin(T * S)));       // under 1 Hz: a slow breathe, never a strobe
            else if (K == 12)
                BitSlot[i].SetPosition(FVector2D(BitX[i] - 72 + ((T * S) % 72), BitY[i]));
            else if (K == 13)
                BitSlot[i].SetPosition(FVector2D(BitX[i], BitY[i] + Ph * ((T * S) % 36)));
        }

        if (TitleText != nullptr && Look == 1 && Level < 2)
            Paint(TitleText, Math::FloorToInt(T * 2) % 2 == 0 ? C(4) : C(7));
        else if (TitleText != nullptr && Look != 0 && Level == 2)
        {
            float Mix = 0.5 + 0.5 * Math::Sin(T * 3);
            Paint(TitleText, C(10) * Mix + C(8) * (1 - Mix));
        }

        bool bTip = TipHit != nullptr && TipHit.IsHovered();
        if (bTip && Tip.GetVisibility() == ESlateVisibility::Collapsed)
            DrawTip();
        Tip.SetVisibility(bTip ? ESlateVisibility::HitTestInvisible : ESlateVisibility::Collapsed);
        NameClock += Dt;
        if (NameClock > 0.5 && Points.GetVisibility() != ESlateVisibility::Collapsed)
        {
            NameClock = 0;
            DrawPointNames();
        }
        else if (NameClock > 0.5 && Full.GetVisibility() != ESlateVisibility::Collapsed)
        {
            NameClock = 0;
            DrawNames();
        }
        float Pulse = 0.65 + 0.35 * Math::Sin(T * 6);
        Appear += Dt;
        for (int i = 0; i < Cards.Num(); i++)
        {
            float In = Math::Clamp((Appear - i * 0.022) / 0.2, 0.0, 1.0);
            bool bOver = CardHits[i].IsHovered() || CardInfo[i].IsHovered();
            float Bob = Level == 2 ? Math::Sin(T * 2.2 + i * 0.55) * 2.5 : 0.0;
            Cards[i].SetRenderOpacity(float32(In));
            Cards[i].SetRenderTranslation(FVector2D(0, (1 - In) * 18 - (bOver ? 4 : 0) + Bob));
            CardGlow[i].SetRenderOpacity(float32(bOver ? 1.0 : 0.0));
            int Hot = CardHot[i];
            CardBig[i].SetRenderOpacity(float32(Hot == 1 ? Pulse : 1.0));
            CardFoot[i].SetRenderOpacity(float32(Hot == 2 ? Pulse : 1.0));
            CardGap[i].SetRenderOpacity(float32(Hot == 3 ? Pulse : 1.0));
            // the wilder levels pulse the top tens and their colour strips as well
            CardPlace[i].SetRenderOpacity(float32(Level >= 1 && CardStar[i] == 1 ? Pulse : 1.0));
            CardStrip[i].SetRenderOpacity(float32(Level >= 1 && Look != 0 ? 0.7 + 0.3 * Math::Sin(T * 3 + i * 0.6) : 1.0));
        }
        for (int i = 0; i < Rim.Num(); i++)
        {
            int Card = i / 4;
            float Wave = 0.5 + 0.5 * Math::Sin(T * 3.5 - Card * 0.55 - (i % 4) * 1.57);
            FLinearColor A = C(4);
            FLinearColor B = C(7);
            if (Look == 1 || Look == 8)
            {
                int Step = Math::FloorToInt(T * 2.5) + Card;
                A = Party(Step);
                B = Party(Step + 2);
            }
            Rim[i].SetColorAndOpacity(A * Wave + B * (1 - Wave));
        }
    }

    UFUNCTION(BlueprintOverride)
    void Tick(FGeometry MyGeometry, float InDeltaTime)
    {
        if (bBuilt)
            Animate(InDeltaTime);
    }

    void Build()
    {
        if (bBuilt)
            return;
        Root = Canvas();
        if (Root == nullptr)
            return;
        SetRootWidget(Root);
        FindFont();
        MainList = VhbMain();
        BList = VhbBSide();
        UVhBoardCache Saved = Cast<UVhBoardCache>(Gameplay::LoadGameFromSlot("VhLbCache2", 0));
        Look = Saved == nullptr ? 0 : Saved.Design;
        Level = Saved != nullptr && Saved.Level == 2 ? 2 : 0;
        Fill();
        bBuilt = true;
    }

    void Tab(float X, float Y, float W, FString Label, TArray<UTextBlock>& Texts, TArray<UImage>& Lines, TArray<UButton>& Hits)
    {
        Texts.Add(Text(Panel, Label, 14, C(8), X + 10, Y + 8));
        Lines.Add(Rect(Panel, C(10), X + 6, Y + 40, W - 12, 4));
        Hits.Add(Button(Panel, X, Y, W, 44));
    }

    // Everything on screen, in the chosen design. Run again when the design changes.
    void Fill()
    {
        Root.ClearChildren();
        Legend.Empty();
        FilterText.Empty();
        SortText.Empty();
        FilterLine.Empty();
        SortLine.Empty();
        Cards.Empty();
        CardHits.Empty();
        CardInfo.Empty();
        CardStrip.Empty();
        CardGlow.Empty();
        CardName.Empty();
        CardPlace.Empty();
        CardPercent.Empty();
        CardBig.Empty();
        CardSub.Empty();
        CardFoot.Empty();
        CardGap.Empty();
        CardHot.Empty();
        DetailA.Empty();
        DetailB.Empty();
        DetailC.Empty();
        CardStar.Empty();
        Rim.Empty();
        TipText.Empty();
        PointsTabs.Empty();
        PRowMark.Empty();
        PRank.Empty();
        PName.Empty();
        PScore.Empty();
        PWins.Empty();
        PPods.Empty();
        PTens.Empty();
        Gain.Empty();
        GainCut.Empty();
        GainPts.Empty();
        PIds.Empty();
        MapMark.Empty();
        MapText.Empty();
        FullFilterText.Empty();
        RowMark.Empty();
        RowRank.Empty();
        RowName.Empty();
        RowTime.Empty();
        RowGap.Empty();
        RowIds.Empty();
        FullShown = 0;
        BitSlot.Empty();
        BitImg.Empty();
        BitKind.Empty();
        BitX.Empty();
        BitY.Empty();
        BitSpeed.Empty();
        BitPhase.Empty();

        UImage Back0 = Rect(Root, FLinearColor(0.0, 0.0, 0.0, 0.94), -2000, -2000, 8000, 6000);
        Back0.SetVisibility(ESlateVisibility::Visible);       // keeps clicks off the game's menu

        Panel = Centred();
        Panel.SetClipping(EWidgetClipping::ClipToBounds);
        Rect(Panel, C(0), 0, 0, 1640, 940);
        Decorate();

        TitleText = Text(Panel, "Leaderboards", 30, C(8), 40, 26);
        for (int i = 0; i < 5; i++)
        {
            Rect(Panel, VhbTier(i), 42 + i * 172, 90, 14, 14);
            Legend.Add(Text(Panel, "", 12, C(9), 64 + i * 172, 87));
        }

        if (Look != 0)
        {
            bool bWild = Level == 2;
            if (bWild)
                Rect(Panel, C(10), 246, 875, 40, 32);
            Text(Panel, ">>", 12, bWild ? C(0) : C(9), 254, 880);
            UButton Wild = Button(Panel, 246, 875, 40, 32);
            Wild.OnClicked.AddUFunction(this, n"BtnOverdrive");
        }
        UButton Boards = Labelled(Panel, "Full boards", 40, 868, 190, 46);
        Boards.OnClicked.AddUFunction(this, n"BtnFull");
        // the plain design name: the >> button already shows whether Overdrive is on
        FString Name = VhbDesignName(VhbVariant(Look, 0));
        UButton Pick = Labelled(Panel, Name, 1014, 36, 264, 50);
        DesignText = Text(Panel, "v", 14, C(10), 1252, 49);
        Pick.OnClicked.AddUFunction(this, n"BtnDesign");
        UButton Fresh = Labelled(Panel, "Refresh", 1290, 36, 160, 50);
        Fresh.OnClicked.AddUFunction(this, n"BtnRefresh");
        UButton Shut = Labelled(Panel, "Close", 1462, 36, 138, 50);
        Shut.OnClicked.AddUFunction(this, n"BtnClose");

        Rect(Panel, Faded(C(8), 0.14), 40, 166, 1560, 2);
        TArray<UButton> Filters;
        Tab(40, 122, 90, "All", FilterText, FilterLine, Filters);
        Tab(136, 122, 110, "Main", FilterText, FilterLine, Filters);
        Tab(252, 122, 150, "B-sides", FilterText, FilterLine, Filters);
        Filters[0].OnClicked.AddUFunction(this, n"FilterAll");
        Filters[1].OnClicked.AddUFunction(this, n"FilterMain");
        Filters[2].OnClicked.AddUFunction(this, n"FilterB");
        TArray<UButton> Sorts;
        Tab(560, 122, 170, "Run order", SortText, SortLine, Sorts);
        Tab(740, 122, 150, "Closest", SortText, SortLine, Sorts);
        Tab(900, 122, 180, "Best place", SortText, SortLine, Sorts);
        Tab(1090, 122, 200, "Worst place", SortText, SortLine, Sorts);
        Tab(1310, 122, 290, "Not ranked", SortText, SortLine, Sorts);
        Sorts[0].OnClicked.AddUFunction(this, n"SortRun");
        Sorts[1].OnClicked.AddUFunction(this, n"SortClosest");
        Sorts[2].OnClicked.AddUFunction(this, n"SortBest");
        Sorts[3].OnClicked.AddUFunction(this, n"SortWorst");
        Sorts[4].OnClicked.AddUFunction(this, n"SortNone");

        for (int i = 0; i < VHB_CARDS; i++)
        {
            int Row = Math::FloorToInt(i / 4.0);
            int Col = i - Row * 4;
            UCanvasPanel Card = Canvas();
            UCanvasPanelSlot CS = Panel.AddChildToCanvas(Card);
            CS.SetPosition(FVector2D(40 + Col * 394, 184 + Row * 168));
            CS.SetSize(FVector2D(378, 156));
            Cards.Add(Card);
            if (Look == 3 || Look == 8 || Look == 10)
                Rect(Card, FLinearColor(0, 0, 0, 0.22), 5, 6, 373, 150);
            // the wilder levels let the background show through a little
            Rect(Card, Faded(C(1), Look == 0 ? 1.0 : 1.0 - Level * 0.07), 0, 0, 378, 156);
            CardGlow.Add(Rect(Card, Faded(C(10), 0.16), 0, 0, 378, 156));
            if (Look == 2 || Look == 4 || Look == 9)
                Frame(Card, C(7), 0, 0, 378, 156, 2);
            if (Look == 1)
                Rect(Card, C(7), 0, 152, 378, 4);
            CardStrip.Add(Rect(Card, VhbTier(5), 0, 0, 7, 156));
            CardName.Add(Text(Card, "", 12, C(3), 22, 10));
            CardPlace.Add(TextRight(Card, 14, C(2), 366, 8));
            CardBig.Add(Text(Card, "", 26, C(2), 22, 36));
            CardPercent.Add(TextRight(Card, 11, C(3), 366, 52));
            CardSub.Add(Text(Card, "", 11, C(2), 22, 96));
            CardFoot.Add(Text(Card, "", 11, C(2), 22, 124));
            CardGap.Add(TextRight(Card, 11, C(4), 366, 124));
            CardHot.Add(0);
            CardStar.Add(0);
            if (Look != 0 && Level == 2)
            {
                Rim.Add(Rect(Card, C(4), 0, 0, 378, 3));
                Rim.Add(Rect(Card, C(4), 375, 0, 3, 156));
                Rim.Add(Rect(Card, C(4), 0, 153, 378, 3));
                Rim.Add(Rect(Card, C(4), 0, 0, 3, 156));
            }
            CardHits.Add(Button(Card, 0, 0, 378, 156));
            // above the card's own button: opens the times instead of the map
            Rect(Card, Faded(C(10), 0.22), 330, 82, 36, 34);
            Text(Card, "i", 14, C(2), 345, 87);
            CardInfo.Add(Button(Card, 330, 82, 36, 34));
        }
        CardInfo[0].OnClicked.AddUFunction(this, n"Info0");
        CardInfo[1].OnClicked.AddUFunction(this, n"Info1");
        CardInfo[2].OnClicked.AddUFunction(this, n"Info2");
        CardInfo[3].OnClicked.AddUFunction(this, n"Info3");
        CardInfo[4].OnClicked.AddUFunction(this, n"Info4");
        CardInfo[5].OnClicked.AddUFunction(this, n"Info5");
        CardInfo[6].OnClicked.AddUFunction(this, n"Info6");
        CardInfo[7].OnClicked.AddUFunction(this, n"Info7");
        CardInfo[8].OnClicked.AddUFunction(this, n"Info8");
        CardInfo[9].OnClicked.AddUFunction(this, n"Info9");
        CardInfo[10].OnClicked.AddUFunction(this, n"Info10");
        CardInfo[11].OnClicked.AddUFunction(this, n"Info11");
        CardInfo[12].OnClicked.AddUFunction(this, n"Info12");
        CardInfo[13].OnClicked.AddUFunction(this, n"Info13");
        CardInfo[14].OnClicked.AddUFunction(this, n"Info14");
        CardInfo[15].OnClicked.AddUFunction(this, n"Info15");
        CardHits[0].OnClicked.AddUFunction(this, n"Card0");
        CardHits[1].OnClicked.AddUFunction(this, n"Card1");
        CardHits[2].OnClicked.AddUFunction(this, n"Card2");
        CardHits[3].OnClicked.AddUFunction(this, n"Card3");
        CardHits[4].OnClicked.AddUFunction(this, n"Card4");
        CardHits[5].OnClicked.AddUFunction(this, n"Card5");
        CardHits[6].OnClicked.AddUFunction(this, n"Card6");
        CardHits[7].OnClicked.AddUFunction(this, n"Card7");
        CardHits[8].OnClicked.AddUFunction(this, n"Card8");
        CardHits[9].OnClicked.AddUFunction(this, n"Card9");
        CardHits[10].OnClicked.AddUFunction(this, n"Card10");
        CardHits[11].OnClicked.AddUFunction(this, n"Card11");
        CardHits[12].OnClicked.AddUFunction(this, n"Card12");
        CardHits[13].OnClicked.AddUFunction(this, n"Card13");
        CardHits[14].OnClicked.AddUFunction(this, n"Card14");
        CardHits[15].OnClicked.AddUFunction(this, n"Card15");

        UButton Prev = Labelled(Panel, "<", 660, 868, 90, 46);
        Prev.OnClicked.AddUFunction(this, n"BtnPrev");
        PageText = Text(Panel, "", 13, C(9), 784, 880);
        UButton Next = Labelled(Panel, ">", 890, 868, 90, 46);
        Next.OnClicked.AddUFunction(this, n"BtnNext");
        BuildTip();
        DecorateFront();

        Menu = Canvas();
        UCanvasPanelSlot MS = Panel.AddChildToCanvas(Menu);
        MS.SetPosition(FVector2D(1014, 90));
        MS.SetSize(FVector2D(264, VHB_DESIGNS * 44 + 12));
        UImage Behind = Rect(Menu, C(0), 0, 0, 264, VHB_DESIGNS * 44 + 12);
        Behind.SetVisibility(ESlateVisibility::Visible);
        Frame(Menu, C(10), 0, 0, 264, VHB_DESIGNS * 44 + 12, 3);
        TArray<UButton> Picks;
        for (int i = 0; i < VHB_DESIGNS; i++)
        {
            float Y = 6 + i * 44;
            int Shown = VhbVariant(i, 0);
            Rect(Menu, VhbCol(Shown, 0), 8, Y + 2, 248, 40);
            Rect(Menu, VhbCol(Shown, 10), 8, Y + 2, i == Look ? 14 : 6, 40);
            FString Label = VhbDesignName(VhbVariant(i, 0));
            Text(Menu, Label, 13, VhbCol(Shown, 8), 28, Y + 10);
            Picks.Add(Button(Menu, 8, Y + 2, 248, 40));
        }
        Picks[0].OnClicked.AddUFunction(this, n"Pick0");
        Picks[1].OnClicked.AddUFunction(this, n"Pick1");
        Picks[2].OnClicked.AddUFunction(this, n"Pick2");
        Picks[3].OnClicked.AddUFunction(this, n"Pick3");
        Picks[4].OnClicked.AddUFunction(this, n"Pick4");
        Picks[5].OnClicked.AddUFunction(this, n"Pick5");
        Picks[6].OnClicked.AddUFunction(this, n"Pick6");
        Picks[7].OnClicked.AddUFunction(this, n"Pick7");
        Picks[8].OnClicked.AddUFunction(this, n"Pick8");
        Picks[9].OnClicked.AddUFunction(this, n"Pick9");
        Picks[10].OnClicked.AddUFunction(this, n"Pick10");
        Menu.SetVisibility(ESlateVisibility::Collapsed);

        Detail = Centred();
        UImage DetailBack = Rect(Detail, C(0), 0, 0, 1640, 940);
        DetailBack.SetVisibility(ESlateVisibility::Visible);
        Rect(Detail, C(1), 40, 172, 1100, 540);
        Rect(Detail, C(10), 40, 172, 7, 540);
        DetailTitle = Text(Detail, "", 30, C(8), 60, 40);
        DetailSub = Text(Detail, "", 16, C(10), 62, 110);
        Text(Detail, "Place", 13, C(3), 62, 190);
        Text(Detail, "Their time", 13, C(3), 420, 190);
        Text(Detail, "You need", 13, C(3), 760, 190);
        for (int i = 0; i < 7; i++)
        {
            float Y = 244 + i * 66;
            DetailA.Add(Text(Detail, "", 18, C(2), 62, Y));
            DetailB.Add(Text(Detail, "", 18, C(3), 420, Y));
            DetailC.Add(Text(Detail, "", 18, C(4), 760, Y));
        }
        UButton Whole = Labelled(Detail, "Full board", 280, 820, 220, 60);
        Whole.OnClicked.AddUFunction(this, n"DetailFull");
        UButton Back = Labelled(Detail, "Back", 60, 820, 200, 60);
        Back.OnClicked.AddUFunction(this, n"BtnBack");
        Detail.SetVisibility(ESlateVisibility::Collapsed);
        BuildFull();
        BuildPoints();
    }

    // ---- data ----------------------------------------------------------------------------------

    FString HourStamp()
    {
        return FDateTime::UtcNow().ToString().LeftChop(6);
    }

    void Open()
    {
        Build();
        if (!bBuilt)
            return;
        if (Cache == nullptr)
            Cache = Cast<UVhBoardCache>(Gameplay::LoadGameFromSlot("VhLbCache2", 0));
        LocalKnown.Empty();
        if (Cache != nullptr && Cache.Version != 2)
        {
            // an earlier build mistook rounded saved times for new bests: read everything again
            for (int i = 0; i < Cache.Have.Num(); i++)
                Cache.Have[i] = 0;
            Cache.Stamp = "";
            Cache.Version = 2;
        }
        if (Cache != nullptr && Cache.Times.Num() != Cache.Names.Num())
        {
            // saved by an earlier build: read the boards again
            Cache.Times.Empty();
            Cache.Fresh.Empty();
            for (int i = 0; i < Cache.Names.Num(); i++)
            {
                Cache.Times.Add("");
                Cache.Fresh.Add(0);
            }
            Cache.Stamp = "";
        }
        if (Cache != nullptr && Cache.WebRank.Num() != Cache.Names.Num())
        {
            Cache.WebScore.Empty();
            Cache.WebRank.Empty();
            for (int i = 0; i < Cache.Names.Num(); i++)
            {
                Cache.WebScore.Add(0);
                Cache.WebRank.Add(0);
            }
            Cache.Stamp = "";
        }
        if (Cache != nullptr && Cache.Who.Num() != Cache.Names.Num())
        {
            Cache.Who.Empty();
            for (int i = 0; i < Cache.Names.Num(); i++)
                Cache.Who.Add("");
            Cache.Stamp = "";
        }
        FString Live = LiveKey();
        if (Cache != nullptr && (Cache.Me == "" || (Live != "" && Cache.Me != Live)))
        {
            for (int i = 0; i < Cache.Names.Num(); i++)
            {
                Cache.Rank[i] = 0;
                Cache.Score[i] = 0;
                Cache.Above[i] = 0;
                Cache.Fresh[i] = 0;
                Cache.WebScore[i] = 0;
                Cache.WebRank[i] = 0;
            }
            Cache.Me = Live;
            Cache.Stamp = "";
        }
        if (Cache != nullptr)
        {
            for (int i = 0; i < Cache.Names.Num(); i++)
                Freshen(i);
        }
        SetVisibility(ESlateVisibility::Visible);
        Detail.SetVisibility(ESlateVisibility::Collapsed);
        if (!bLoading && (Cache == nullptr || Cache.Names.Num() == 0 || Cache.Stamp != HourStamp()))
            Fetch();
        Appear = 0;
        Menu.SetVisibility(ESlateVisibility::Collapsed);
        Full.SetVisibility(ESlateVisibility::Collapsed);
        Points.SetVisibility(ESlateVisibility::Collapsed);
        Sort();
        Draw();
    }

    void Fetch()
    {
        bLoading = true;
        bFailed = false;
        NextToAsk = 0;
        InFlight = 0;
        Done = 0;
        FVholumeDownloadBytesDelegate Got;
        Got.BindUFunction(this, n"GotList");
        VholumeHttp::DownloadBytesFromUrl(9000, "https://steamcommunity.com/stats/4131730/leaderboards/?xml=1", Got);
    }

    UFUNCTION()
    void GotList(int64 RequestId, bool bSuccess, const TArray<uint8>& Bytes)
    {
        TArray<FString> Parts;
        if (bSuccess)
            Parts = String::ParseIntoArray(GhostReplayFile::BytesToString(Bytes), "<lbid>", true);
        if (Parts.Num() < 2)
        {
            bLoading = false;
            bFailed = true;
            Draw();
            return;
        }
        UVhBoardCache Old = Cache;
        Cache = Cast<UVhBoardCache>(Gameplay::CreateSaveGameObject(TSubclassOf<USaveGame>(UVhBoardCache::StaticClass())));
        Cache.Version = 2;
        if (Old != nullptr)
        {
            Cache.Filter = Old.Filter;
            Cache.SortMode = Old.SortMode;
            Cache.Design = Old.Design;
            Cache.Level = Old.Level;
            Cache.Me = Old.Me;
        }
        if (LiveKey() != "")
            Cache.Me = LiveKey();
        for (int i = 1; i < Parts.Num(); i++)
        {
            TArray<FString> Head = String::ParseIntoArray(Parts[i], "</lbid>", true);
            if (Head.Num() < 2)
                continue;
            FString Row = Head[1].Replace("<name>", "").Replace("</name><display_name>", "|").Replace("</display_name><entries>", "|").Replace("</entries>", "|");
            TArray<FString> F = String::ParseIntoArray(Row, "|", true);
            if (F.Num() < 3)
                continue;
            // keep the previous figures on screen while the new ones arrive
            int Was = Old == nullptr ? -1 : IndexOfName(Old, F[0]);
            Cache.Names.Add(F[0]);
            Cache.Titles.Add(F[1]);
            Cache.Ids.Add(Head[0]);
            Cache.Players.Add(String::Conv_StringToInt(F[2]));
            Cache.Have.Add(Was < 0 ? 0 : Old.Have[Was]);
            Cache.Rank.Add(Was < 0 ? 0 : Old.Rank[Was]);
            Cache.Score.Add(Was < 0 ? 0 : Old.Score[Was]);
            Cache.T1.Add(Was < 0 ? 0 : Old.T1[Was]);
            Cache.T10.Add(Was < 0 ? 0 : Old.T10[Was]);
            Cache.T20.Add(Was < 0 ? 0 : Old.T20[Was]);
            Cache.T50.Add(Was < 0 ? 0 : Old.T50[Was]);
            Cache.T100.Add(Was < 0 ? 0 : Old.T100[Was]);
            Cache.T200.Add(Was < 0 ? 0 : Old.T200[Was]);
            Cache.Above.Add(Was < 0 ? 0 : Old.Above[Was]);
            Cache.Times.Add(Was < 0 ? "" : Old.Times[Was]);
            Cache.Fresh.Add(Was < 0 ? 0 : Old.Fresh[Was]);
            Cache.Who.Add(Was < 0 ? "" : Old.Who[Was]);
            Cache.WebScore.Add(Was < 0 ? 0 : Old.WebScore[Was]);
            Cache.WebRank.Add(Was < 0 ? 0 : Old.WebRank[Was]);
        }
        for (int i = 0; i < VHB_AT_ONCE; i++)
            AskNext();
        Sort();
        Draw();
    }

    int IndexOfName(UVhBoardCache C, FString Name)
    {
        for (int i = 0; i < C.Names.Num(); i++)
        {
            if (C.Names[i] == Name)
                return i;
        }
        return -1;
    }

    void AskNext()
    {
        if (NextToAsk >= Cache.Names.Num())
            return;
        int i = NextToAsk;
        NextToAsk++;
        InFlight++;
        FString Id = Cache.Ids[i];
        FVholumeDownloadBytesDelegate Got;
        Got.BindUFunction(this, n"GotBoard");
        VholumeHttp::DownloadBytesFromUrl(i, f"https://steamcommunity.com/stats/4131730/leaderboards/{Id}/?xml=1&start=1&end=201", Got);
    }

    UFUNCTION()
    void GotBoard(int64 RequestId, bool bSuccess, const TArray<uint8>& Bytes)
    {
        InFlight--;
        Done++;
        int b = int(RequestId);
        if (bSuccess && b >= 0 && b < Cache.Names.Num())
        {
            ReadBoard(b, GhostReplayFile::BytesToString(Bytes));
            Freshen(b);
        }
        else
            bFailed = true;
        AskNext();
        if (InFlight <= 0 && NextToAsk >= Cache.Names.Num())
        {
            bLoading = false;
            if (!bFailed)
                Cache.Stamp = HourStamp();
            Gameplay::SaveGameToSlot(Cache, "VhLbCache2", 0);
            Sort();
            if (Points.GetVisibility() != ESlateVisibility::Collapsed)
            {
                Tally();
                DrawPoints();
            }
        }
        Draw();
    }

    void ReadBoard(int b, FString Xml)
    {
        FString Me = MyKey();
        TArray<FString> Parts = String::ParseIntoArray(Xml, "<entry>", true);
        TArray<int> At;                      // At[r] = time of place r
        At.Add(0);
        FString Ids = "";
        int Rank = 0;
        int Score = 0;
        for (int i = 1; i < Parts.Num(); i++)
        {
            FString Row = Parts[i].Replace("<steamid>", "").Replace("</steamid><score>", "|").Replace("</score><rank>", "|").Replace("</rank>", "|");
            TArray<FString> F = String::ParseIntoArray(Row, "|", true);
            if (F.Num() < 3)
                continue;
            int Time = String::Conv_StringToInt(F[1]);
            At.Add(Time);
            FString One0 = F[0];
            Ids += f"{One0},";
            if (F[0] == Me)
            {
                Rank = At.Num() - 1;
                Score = Time;
            }
        }
        if (At.Num() < 2)
            return;
        Cache.Have[b] = 1;
        if (Me != "")
        {
            Cache.Rank[b] = Rank;
            Cache.Score[b] = Score;
        }
        Cache.T1[b] = At[1];
        Cache.T10[b] = At.Num() > 10 ? At[10] : 0;
        Cache.T20[b] = At.Num() > 20 ? At[20] : 0;
        Cache.T50[b] = At.Num() > 50 ? At[50] : 0;
        Cache.T100[b] = At.Num() > 100 ? At[100] : 0;
        Cache.T200[b] = At.Num() > 200 ? At[200] : 0;
        Cache.Above[b] = Rank > 1 ? At[Rank - 1] : 0;
        FString All = "";
        for (int i = 1; i < At.Num(); i++)
        {
            int One = At[i];
            All += f"{One},";
        }
        Cache.Times[b] = All;
        Cache.Who[b] = Ids;
        if (Me != "")
        {
            Cache.WebScore[b] = Score;
            Cache.WebRank[b] = Rank;
            Cache.Fresh[b] = 0;
        }
    }

    // ---- what to show --------------------------------------------------------------------------

    // The next goal from your place: 200, 100, 50, 20 or 10; inside the top 10 the place above. 0 = none.
    int TargetOf(int b)
    {
        int R = Cache.Rank[b];
        if (R == 0)
            return 200;
        if (R > 100)
            return 100;
        if (R > 50)
            return 50;
        if (R > 20)
            return 20;
        if (R > 10)
            return 10;
        return R - 1;
    }

    int TargetTime(int b)
    {
        int T = TargetOf(b);
        if (T == 200)
            return Cache.T200[b];
        if (T == 100)
            return Cache.T100[b];
        if (T == 50)
            return Cache.T50[b];
        if (T == 20)
            return Cache.T20[b];
        if (Cache.Rank[b] > 10)
            return Cache.T10[b];
        return Cache.Above[b];
    }

    int Pos(const TArray<FString>& List, FString Name)
    {
        for (int i = 0; i < List.Num(); i++)
        {
            if (List[i] == Name)
                return i;
        }
        return -1;
    }

    // Where a map sits in a full run: racetrack, main levels, B-sides, then the two whole-game boards.
    int RunKey(int b)
    {
        FString N = Cache.Names[b];
        if (N == "vholume_main")
            return 2000;
        if (N == "vholume_bside")
            return 2001;
        if (N == "Gold_Credits00")
            return 1500;
        int m = Pos(MainList, N);
        if (m >= 0)
            return m;
        int s = Pos(BList, N);
        if (s >= 0)
            return 100 + s;
        return 1000 + b;
    }

    bool InFilter(int b)
    {
        if (Cache.Filter == 1)
            return Pos(MainList, Cache.Names[b]) >= 0;
        if (Cache.Filter == 2)
            return Pos(BList, Cache.Names[b]) >= 0;
        return true;
    }

    int Need(int b)
    {
        return Cache.Rank[b] <= 1 ? 90000000 : Cache.Score[b] - TargetTime(b) + 1;
    }

    // -1 = not shown under this tab. The two whole-game boards always come first.
    int Key(int b)
    {
        if (!InFilter(b))
            return -1;
        int Mode = Cache.SortMode;
        bool bMain = Cache.Names[b] == "vholume_main";
        if (bMain || Cache.Names[b] == "vholume_bside")
        {
            if (Mode == 4 && (Cache.Have[b] == 0 || Cache.Rank[b] > 0))
                return -1;
            return bMain ? 0 : 1;
        }
        int K = OrderKey(b, Mode);
        return K < 0 ? -1 : K + 10;
    }

    int OrderKey(int b, int Mode)
    {
        if (Mode == 0)
            return RunKey(b);
        int R = Cache.Rank[b];
        if (Mode == 4)
            return Cache.Have[b] == 1 && R == 0 ? RunKey(b) : -1;
        if (Cache.Have[b] == 0)
            return 99000000 + RunKey(b);
        if (R == 0)
            return -1;
        if (Mode == 1)
            return Need(b);
        if (Mode == 2)
            return R * 100000 + Math::Min(Need(b), 99999);
        return (1000 - R) * 100000 + Math::Min(Need(b), 99999);
    }

    void Sort()
    {
        Order.Empty();
        if (Cache == nullptr)
            return;
        TArray<int> Keys;
        for (int b = 0; b < Cache.Names.Num(); b++)
        {
            int K = Key(b);
            if (K < 0)
                continue;
            int At = 0;
            while (At < Keys.Num() && Keys[At] <= K)
                At++;
            Keys.Insert(K, At);
            Order.Insert(b, At);
        }
    }

    FString Clock(int Ms)
    {
        int M = Math::FloorToInt(Ms / 60000.0);
        int Rem = Ms - M * 60000;
        int S = Math::FloorToInt(Rem / 1000.0);
        int Milli = Rem - S * 1000;
        FString MS = Milli < 10 ? f"00{Milli}" : (Milli < 100 ? f"0{Milli}" : f"{Milli}");
        FString SS = S < 10 ? f"0{S}" : f"{S}";
        return f"{M}:{SS}.{MS}";
    }

    FString Gap(int Ms)
    {
        int S = Math::FloorToInt(Ms / 1000.0);
        int Milli = Ms - S * 1000;
        FString MS = Milli < 10 ? f"00{Milli}" : (Milli < 100 ? f"0{Milli}" : f"{Milli}");
        return f"{S}.{MS}s";
    }

    FString Short(int Ms)
    {
        return Ms >= 60000 ? Clock(Ms) : Gap(Ms);
    }

    // Exact best from your saved ghosts in ms (0 = none). Updated the moment you finish.
    int LocalMs(int b)
    {
        FString Name = Cache.Names[b];
        int Ms = 0;
        if (!LocalKnown.Find(Name, Ms))
        {
            Ms = VhbGhostBestMs(Name);
            LocalKnown.Add(Name, Ms);
        }
        return Ms;
    }

    // The game's saved best, which it rounds down to 0.05 s: only for maps with no ghost file and no place.
    int RoughMs(int b)
    {
        UGhostReplaySubsystem GS = GetGhostReplaySubsystem();
        if (GS == nullptr)
            return 0;
        float64 Sec = GS.GetSavedBestSecondsOrNegative(Cache.Names[b], false, false);
        return Sec > 0.0 ? Math::FloorToInt(Sec * 1000.0 + 0.5) : 0;
    }

    // Steam's page can be an hour behind. A better in-game best is placed among its times straight away.
    void Freshen(int b)
    {
        if (b < 0 || b >= Cache.Times.Num() || Cache.Have[b] == 0 || Cache.Times[b] == "")
            return;
        if (MyKey() == "")
            return;
        int Mine = LocalMs(b);
        // 2 ms of slack so rounding never counts as a new best
        if (Mine <= 0 || (Cache.Score[b] > 0 && Mine > Cache.Score[b] - 2))
            return;
        TArray<FString> Parts = String::ParseIntoArray(Cache.Times[b], ",", true);
        int Rank = 1;
        int Ahead = 0;
        for (int i = 0; i < Parts.Num(); i++)
        {
            int Theirs = String::Conv_StringToInt(Parts[i]);
            if (Theirs > Mine)
                break;
            Rank++;
            Ahead = Theirs;
        }
        if (Rank > 200)
            return;
        Cache.Rank[b] = Rank;
        Cache.Score[b] = Mine;
        Cache.Above[b] = Ahead;
        Cache.Fresh[b] = 1;
    }

    // Your time in ms: your place's time, else your saved best (0 = none).
    int MineMs(int b)
    {
        if (Cache.Score[b] > 0)
            return Cache.Score[b];
        int Exact = LocalMs(b);
        return Exact > 0 ? Exact : RoughMs(b);
    }

    bool IsRough(int b)
    {
        return Cache.Score[b] <= 0 && LocalMs(b) <= 0;
    }

    // "top 0.01%" for the sharp end, "top 3.3%" further down.
    FString TopPercent(int Rank, int People)
    {
        if (Rank <= 0 || People <= 0)
            return "";
        int Hundredths = Math::CeilToInt(Rank * 10000.0 / People);
        if (Hundredths < 100)
            return Hundredths < 10 ? f"top 0.0{Hundredths}%" : f"top 0.{Hundredths}%";
        int Tenths = Math::CeilToInt(Rank * 1000.0 / People);
        int Whole = Math::FloorToInt(Tenths / 10.0);
        int Part = Tenths - Whole * 10;
        return f"top {Whole}.{Part}%";
    }

    void Blank(int i)
    {
        Say(CardPlace[i], "");
        Say(CardPercent[i], "");
        Say(CardBig[i], "");
        Say(CardSub[i], "");
        Say(CardFoot[i], "");
        Say(CardGap[i], "");
        CardHot[i] = 0;
        CardStar[i] = 0;
    }

    void DrawCard(int i, int b, int Mode)
    {
        Say(CardName[i], Cache.Titles[b]);
        Blank(i);
        if (Cache.Have[b] == 0)
        {
            CardStrip[i].SetColorAndOpacity(VhbTier(5));
            Paint(CardBig[i], C(3));
            Say(CardBig[i], "...");
            return;
        }
        int R = Cache.Rank[b];
        int Mine = MineMs(b);
        CardStrip[i].SetColorAndOpacity(VhbTier(VhbTierOf(R)));

        // the next goal, the time it takes and how far off you are
        int Goal = TargetOf(b);
        int Chase = R == 1 ? 0 : TargetTime(b);
        FString Label = R > 0 && R <= 10 ? f"#{Goal}" : f"top {Goal}";
        bool bRough = Mine > 0 && IsRough(b);
        FString Approx = bRough ? "~" : "";
        FString TimeLine = "no time set";
        if (Mine > 0)
        {
            FString T = Clock(Mine);
            TimeLine = f"your time  {Approx}{T}";
        }
        FString ChaseLine = f"{Label}:  any finish";
        if (Chase > 0)
        {
            FString T = Clock(Chase);
            ChaseLine = f"{Label}:  {T}";
        }
        FString GapText = "";
        FString GapLine = "";
        if (Mine > 0 && Chase > 0)
        {
            if (Mine >= Chase + (bRough ? 50 : 0))
            {
                GapText = Short(Mine - Chase + 1);
                GapLine = bRough ? f"about {GapText} to go" : f"{GapText} to go";
            }
            else
                GapLine = bRough ? "" : "not on Steam's board";      // your own best would make it
        }
        if (R == 1)
        {
            ChaseLine = "you hold 1st";
            GapText = "1st";
        }

        // What flashes, by tab: run order and closest, a tenth or less to go; best place, your top tens;
        // worst place, a quick climb (0.3 s); not ranked, nearly on the board (0.5 s).
        int Short0 = Mine > 0 && Chase > 0 && Mine >= Chase ? Mine - Chase + 1 : 0;
        if (Mode == 0 && Short0 > 0 && Short0 <= 100)
            CardHot[i] = 2;
        if (Mode == 1 && Short0 > 0 && Short0 <= 100)
            CardHot[i] = 1;
        if (Mode == 2 && R > 0 && R <= 10)
            CardHot[i] = 1;
        if (Mode == 3 && Short0 > 0 && Short0 <= 300)
            CardHot[i] = 3;
        if (Mode == 4 && Short0 > 0 && Short0 <= 500)
            CardHot[i] = 2;
        CardStar[i] = R > 0 && R <= 10 && Mode != 2 && Mode != 3 ? 1 : 0;
        Say(CardPlace[i], R > 0 ? f"#{R}" : "");
        Paint(CardPlace[i], R > 0 && R <= 10 ? C(6) : (R > 0 ? C(2) : C(3)));
        bool bNew = R > 0 && Cache.Fresh[b] == 1;
        Say(CardPercent[i], R == 0 ? "not ranked" : (bNew ? "new PB" : TopPercent(R, Cache.Players[b])));
        Paint(CardPercent[i], bNew ? C(4) : C(3));
        Paint(CardBig[i], C(2));

        if (Mode == 0)                        // run order: your time
        {
            FString Own = Clock(Mine);
            Say(CardBig[i], Mine > 0 ? f"{Approx}{Own}" : "no time");
            Say(CardSub[i], ChaseLine);
            Say(CardFoot[i], GapLine);
            Paint(CardFoot[i], C(4));
        }
        else if (Mode == 1)                   // closest: the gap
        {
            Paint(CardBig[i], C(4));
            Say(CardBig[i], GapText != "" ? GapText : "-");
            Say(CardSub[i], TimeLine);
            Say(CardFoot[i], ChaseLine);
            Paint(CardFoot[i], C(2));
        }
        else if (Mode == 4)                   // not ranked: the time that gets you on the board
        {
            Say(CardBig[i], Chase > 0 ? Clock(Chase) : "finish");
            Say(CardSub[i], TimeLine);
            Say(CardFoot[i], GapLine);
            Paint(CardFoot[i], C(4));
        }
        else                                  // best / worst place: the place
        {
            Paint(CardBig[i], R > 0 && R <= 10 ? C(6) : C(2));
            Say(CardBig[i], R > 0 ? f"#{R}" : "-");
            Say(CardPlace[i], "");
            Say(CardSub[i], TimeLine);
            Say(CardFoot[i], ChaseLine);
            Paint(CardFoot[i], C(2));
            Say(CardGap[i], R > 1 && GapText != "" ? f"{GapText} to go" : "");
        }
    }

    void Draw()
    {
        if (!bBuilt)
            return;
        int Total = Cache == nullptr ? 0 : Cache.Names.Num();
        int Filter = Cache == nullptr ? 0 : Cache.Filter;
        int Mode = Cache == nullptr ? 1 : Cache.SortMode;
        int Maps = 0;
        int Ten = 0;
        int Twenty = 0;
        int Fifty = 0;
        int Hundred = 0;
        int Ranked = 0;
        int None = 0;
        for (int b = 0; b < Total; b++)
        {
            if (!InFilter(b))
                continue;
            Maps++;
            int R = Cache.Rank[b];
            if (R > 0)
                Ranked++;
            if (R > 0 && R <= 10)
                Ten++;
            if (R > 0 && R <= 20)
                Twenty++;
            if (R > 0 && R <= 50)
                Fifty++;
            if (R > 0 && R <= 100)
                Hundred++;
            if (Cache.Have[b] == 1 && R == 0)
                None++;
        }
        for (int i = 0; i < FilterText.Num(); i++)
        {
            Paint(FilterText[i], i == Filter ? C(8) : C(9));
            FilterLine[i].SetVisibility(i == Filter ? ESlateVisibility::HitTestInvisible : ESlateVisibility::Collapsed);
        }
        for (int i = 0; i < SortText.Num(); i++)
        {
            Paint(SortText[i], i == Mode ? C(8) : C(9));
            SortLine[i].SetVisibility(i == Mode ? ESlateVisibility::HitTestInvisible : ESlateVisibility::Collapsed);
        }
        Say(SortText[4], f"Not ranked ({None})");
        Say(Legend[0], f"Top 10: {Ten}");
        Say(Legend[1], f"Top 20: {Twenty}");
        Say(Legend[2], f"Top 50: {Fifty}");
        Say(Legend[3], f"Top 100: {Hundred}");
        Say(Legend[4], f"Top 200: {Ranked} of {Maps}");
        if (bLoading)
        {
            int Count = Done;
            Say(Status, f"Reading Steam... {Count} of {Total}");
        }
        else if (bFailed)
            Say(Status, "Steam unreachable: showing saved figures");
        else
        {
            int Waiting = NewCount();
            FString Next = NextUpdate();
            Say(Status, Waiting > 0 ? f"(?) {Waiting} new PB, Steam updates {Next}" : f"(?) Steam updates {Next}");
            if (MyKey() == "")
                Say(Status, "Steam not signed in: your places are hidden");
        }

        int Pages = Math::Max(1, Math::CeilToInt(Order.Num() / 16.0));
        Page = Math::Clamp(Page, 0, Pages - 1);
        int PageNo = Page + 1;
        Say(PageText, f"{PageNo} / {Pages}");

        for (int i = 0; i < VHB_CARDS; i++)
        {
            int n = Page * VHB_CARDS + i;
            if (n >= Order.Num())
            {
                Cards[i].SetVisibility(ESlateVisibility::Collapsed);
                Say(CardName[i], "");
                Blank(i);
                continue;
            }
            Cards[i].SetVisibility(ESlateVisibility::SelfHitTestInvisible);
            DrawCard(i, Order[n], Mode);
        }
    }

    void Row(int i, FString Place, int b, int TheirTime)
    {
        Say(DetailA[i], Place);
        Say(DetailB[i], TheirTime > 0 ? Clock(TheirTime) : "-");
        int Mine = MineMs(b);
        if (TheirTime <= 0 || Mine <= 0)
            Say(DetailC[i], "-");
        else if (Mine <= TheirTime)
            Say(DetailC[i], "done");
        else
            Say(DetailC[i], Gap(Mine - TheirTime + 1));
    }

    // The level behind a board. The two campaign totals have none.
    FString LevelPath(FString Name)
    {
        if (Name == "vholume_main" || Name == "vholume_bside")
            return "";
        if (Name == "afterwork_00")
            return "/Game/Levels/" + Name;
        if (Name == "ConaptProject00")
            return "/Game/Levels/ConaptProject/" + Name;
        if (Name == "conapt00_inbounds" || Name == "Demo00_Conapt00" || Name == "Demo01_Conapt01"
            || Name == "Demo02_Fastlife00" || Name == "Demo03_Sewers00" || Name == "Demo03_Sewers02"
            || Name == "Demo04_Sewers01" || Name == "Demo07_Showers00" || Name == "Demo10_Dam")
            return "/Game/Levels/DemoConapt/" + Name;
        return "/Game/Levels/Gold/" + Name;
    }

    // A click on a card loads its map; a total has no map, so it shows its times.
    void PlayCard(int i)
    {
        int n = Page * VHB_CARDS + i;
        if (n >= Order.Num())
            return;
        FString Path = LevelPath(Cache.Names[Order[n]]);
        if (Path == "")
        {
            ShowCard(i);
            return;
        }
        Gameplay::OpenLevel(FName(Path), true, "");
    }

    void ShowCard(int i)
    {
        int n = Page * VHB_CARDS + i;
        if (n >= Order.Num() || Cache.Have[Order[n]] == 0)
            return;
        int b = Order[n];
        DetailMap = b;
        int R = Cache.Rank[b];
        int People = Cache.Players[b];
        Say(DetailTitle, Cache.Titles[b]);
        if (R > 0)
        {
            FString Mine = Clock(Cache.Score[b]);
            FString Percent = TopPercent(R, People);
            Say(DetailSub, f"#{R} of {People}   {Percent}   {Mine}");
        }
        else if (MineMs(b) > 0)
        {
            FString Mine = Clock(MineMs(b));
            Say(DetailSub, f"not ranked in the top 200   your time {Mine}   ({People} players)");
        }
        else
            Say(DetailSub, f"no time set   ({People} players)");
        Row(0, "1st", b, Cache.T1[b]);
        Row(1, "Top 10", b, Cache.T10[b]);
        Row(2, "Top 20", b, Cache.T20[b]);
        Row(3, "Top 50", b, Cache.T50[b]);
        Row(4, "Top 100", b, Cache.T100[b]);
        Row(5, "Top 200", b, Cache.T200[b]);
        if (R > 1)
        {
            int Up = R - 1;
            Row(6, f"Next place (#{Up})", b, Cache.Above[b]);
        }
        else
        {
            Say(DetailA[6], "");
            Say(DetailB[6], "");
            Say(DetailC[6], "");
        }
        Detail.SetVisibility(ESlateVisibility::Visible);
    }

    // ---- the popup over the status line --------------------------------------------------------

    int NewCount()
    {
        int N = 0;
        if (Cache == nullptr)
            return 0;
        for (int b = 0; b < Cache.Fresh.Num(); b++)
        {
            if (Cache.Fresh[b] == 1 && Cache.Have[b] == 1)
                N++;
        }
        return N;
    }

    // Steam's pages are rewritten about on the hour: the next whole hour, on your clock.
    FString NextUpdate()
    {
        TArray<FString> Halves = String::ParseIntoArray(FDateTime::Now().ToString(), "-", true);
        if (Halves.Num() < 2)
            return "hourly";
        TArray<FString> Clocks = String::ParseIntoArray(Halves[1], ".", true);
        if (Clocks.Num() < 2)
            return "hourly";
        int Hour = (String::Conv_StringToInt(Clocks[0]) + 1) % 24;
        int Mins = 60 - String::Conv_StringToInt(Clocks[1]);
        FString HH = Hour < 10 ? f"0{Hour}" : f"{Hour}";
        return f"about {HH}:00 ({Mins} min)";
    }

    void BuildTip()
    {
        Rect(Panel, C(0), 1030, 876, 570, 32);
        TipHit = Button(Panel, 1030, 876, 570, 32);
        Status = Text(Panel, "", 11, C(9), 1041, 882);
        Tip = Canvas();
        UCanvasPanelSlot TS = Panel.AddChildToCanvas(Tip);
        TS.SetPosition(FVector2D(700, 420));
        TS.SetSize(FVector2D(900, 440));
        Tip.SetVisibility(ESlateVisibility::Collapsed);
        Rect(Tip, C(1), 0, 0, 900, 440);
        Frame(Tip, C(4), 0, 0, 900, 440, 3);
        for (int i = 0; i < 14; i++)
            TipText.Add(Text(Tip, "", i == 0 ? 14 : 11, i == 0 ? C(4) : C(2), 24, 16 + i * 29 + (i > 0 ? 8 : 0)));
    }

    void DrawTip()
    {
        for (int i = 0; i < TipText.Num(); i++)
            Say(TipText[i], "");
        FString Next = NextUpdate();
        Say(TipText[0], f"Next Steam update: {Next}");
        Say(TipText[1], "Steam's public leaderboards are rewritten about once an hour.");
        Say(TipText[2], "new PB: your saved run beats what Steam shows. Your place is");
        Say(TipText[3], "worked out from the saved times, then corrected at the next update.");
        if (Cache == nullptr || NewCount() == 0)
        {
            Say(TipText[5], "No new PBs waiting.");
            return;
        }
        int Line = 5;
        int Left = NewCount();
        for (int b = 0; b < Cache.Names.Num(); b++)
        {
            if (Cache.Fresh[b] != 1 || Cache.Have[b] != 1)
                continue;
            if (Line == 13 && Left > 1)
            {
                Say(TipText[13], f"and {Left} more");
                return;
            }
            FString Map = Cache.Titles[b];
            FString Mine = Clock(Cache.Score[b]);
            int R = Cache.Rank[b];
            FString Was = "not listed";
            if (Cache.WebScore[b] > 0)
            {
                FString Old = Clock(Cache.WebScore[b]);
                int OldRank = Cache.WebRank[b];
                Was = f"{Old} #{OldRank}";
            }
            Say(TipText[Line], f"{Map}:  {Mine}  about #{R}   (Steam: {Was})");
            Line++;
            Left--;
        }
    }

    // ---- full boards ---------------------------------------------------------------------------

    void BuildFull()
    {
        Full = Centred();
        UImage Back0 = Rect(Full, C(0), 0, 0, 1640, 940);
        Back0.SetVisibility(ESlateVisibility::Visible);
        Text(Full, "Full boards", 26, C(8), 40, 30);
        UButton Scores = Labelled(Full, "Points", 1462, 30, 138, 50);
        Scores.OnClicked.AddUFunction(this, n"BtnPoints");
        TArray<UButton> Filters;
        FullFilterText.Add(Text(Full, "All", 14, C(8), 50, 104));
        Filters.Add(Button(Full, 40, 96, 90, 44));
        FullFilterText.Add(Text(Full, "Main", 14, C(8), 146, 104));
        Filters.Add(Button(Full, 136, 96, 110, 44));
        FullFilterText.Add(Text(Full, "B-sides", 14, C(8), 262, 104));
        Filters.Add(Button(Full, 252, 96, 150, 44));
        Filters[0].OnClicked.AddUFunction(this, n"FullAll");
        Filters[1].OnClicked.AddUFunction(this, n"FullMain");
        Filters[2].OnClicked.AddUFunction(this, n"FullB");

        TArray<UButton> Maps;
        for (int i = 0; i < 16; i++)
        {
            float Y = 152 + i * 42;
            Rect(Full, C(1), 40, Y, 362, 38);
            MapMark.Add(Rect(Full, C(10), 40, Y, 8, 38));
            MapText.Add(Text(Full, "", 12, C(2), 62, Y + 10));
            Maps.Add(Button(Full, 40, Y, 362, 38));
        }
        Maps[0].OnClicked.AddUFunction(this, n"Map0");
        Maps[1].OnClicked.AddUFunction(this, n"Map1");
        Maps[2].OnClicked.AddUFunction(this, n"Map2");
        Maps[3].OnClicked.AddUFunction(this, n"Map3");
        Maps[4].OnClicked.AddUFunction(this, n"Map4");
        Maps[5].OnClicked.AddUFunction(this, n"Map5");
        Maps[6].OnClicked.AddUFunction(this, n"Map6");
        Maps[7].OnClicked.AddUFunction(this, n"Map7");
        Maps[8].OnClicked.AddUFunction(this, n"Map8");
        Maps[9].OnClicked.AddUFunction(this, n"Map9");
        Maps[10].OnClicked.AddUFunction(this, n"Map10");
        Maps[11].OnClicked.AddUFunction(this, n"Map11");
        Maps[12].OnClicked.AddUFunction(this, n"Map12");
        Maps[13].OnClicked.AddUFunction(this, n"Map13");
        Maps[14].OnClicked.AddUFunction(this, n"Map14");
        Maps[15].OnClicked.AddUFunction(this, n"Map15");
        UButton Up = Labelled(Full, "< maps", 40, 840, 176, 50);
        Up.OnClicked.AddUFunction(this, n"MapsUp");
        UButton Down = Labelled(Full, "maps >", 226, 840, 176, 50);
        Down.OnClicked.AddUFunction(this, n"MapsDown");

        Rect(Full, C(1), 430, 96, 1170, 726);
        FullTitle = Text(Full, "", 22, C(2), 456, 108);
        FullSub = Text(Full, "", 12, C(3), 458, 150);
        Text(Full, "Place", 11, C(3), 456, 178);
        Text(Full, "Player", 11, C(3), 600, 178);
        Text(Full, "Time", 11, C(3), 1220, 178);
        Text(Full, "Against you", 11, C(3), 1420, 178);
        for (int i = 0; i < 20; i++)
        {
            float Y = 204 + i * 30;
            RowMark.Add(Rect(Full, Faded(C(4), 0.25), 440, Y - 3, 1150, 29));
            RowRank.Add(Text(Full, "", 12, C(2), 456, Y));
            RowName.Add(Text(Full, "", 12, C(2), 600, Y));
            RowTime.Add(Text(Full, "", 12, C(2), 1220, Y));
            RowGap.Add(Text(Full, "", 12, C(3), 1420, Y));
        }

        UButton Top = Labelled(Full, "Top", 430, 840, 120, 50);
        Top.OnClicked.AddUFunction(this, n"FullTop");
        UButton Back200 = Labelled(Full, "- 200", 560, 840, 120, 50);
        Back200.OnClicked.AddUFunction(this, n"FullBack200");
        UButton Back20 = Labelled(Full, "- 20", 690, 840, 120, 50);
        Back20.OnClicked.AddUFunction(this, n"FullBack20");
        UButton On20 = Labelled(Full, "+ 20", 820, 840, 120, 50);
        On20.OnClicked.AddUFunction(this, n"FullOn20");
        UButton On200 = Labelled(Full, "+ 200", 950, 840, 120, 50);
        On200.OnClicked.AddUFunction(this, n"FullOn200");
        UButton Me = Labelled(Full, "My place", 1080, 840, 170, 50);
        Me.OnClicked.AddUFunction(this, n"FullMe");
        UButton Out = Labelled(Full, "Back", 1462, 840, 138, 50);
        Out.OnClicked.AddUFunction(this, n"FullClose");
        Full.SetVisibility(ESlateVisibility::Collapsed);
    }

    void FullMapList()
    {
        MapList.Empty();
        TArray<int> Keys;
        for (int b = 0; b < Cache.Names.Num(); b++)
        {
            if (FullFilter == 1 && Pos(MainList, Cache.Names[b]) < 0)
                continue;
            if (FullFilter == 2 && Pos(BList, Cache.Names[b]) < 0)
                continue;
            int K = RunKey(b);
            if (Cache.Names[b] == "vholume_main")
                K = -2;
            if (Cache.Names[b] == "vholume_bside")
                K = -1;
            int At = 0;
            while (At < Keys.Num() && Keys[At] <= K)
                At++;
            Keys.Insert(K, At);
            MapList.Insert(b, At);
        }
    }

    void DrawMaps()
    {
        for (int i = 0; i < 3; i++)
            Paint(FullFilterText[i], i == FullFilter ? C(8) : C(9));
        for (int i = 0; i < 16; i++)
        {
            int n = MapPage * 16 + i;
            bool bHave = n < MapList.Num();
            Say(MapText[i], bHave ? Cache.Titles[MapList[n]] : "");
            MapMark[i].SetVisibility(bHave && MapList[n] == FullBoard ? ESlateVisibility::HitTestInvisible : ESlateVisibility::Collapsed);
        }
    }

    // Opens the view on one board (or keeps the last one), at the top or around your own place.
    void FullOpen(int b)
    {
        if (Cache == nullptr || Cache.Names.Num() == 0)
            return;
        FullMapList();
        if (b >= 0)
            FullBoard = b;
        if (FullBoard < 0 || FullBoard >= Cache.Names.Num())
            FullBoard = MapList[0];
        int At = 0;
        for (int i = 0; i < MapList.Num(); i++)
        {
            if (MapList[i] == FullBoard)
                At = i;
        }
        MapPage = Math::FloorToInt(At / 16.0);
        Full.SetVisibility(ESlateVisibility::SelfHitTestInvisible);
        FullGo(1);
    }

    void FullGo(int Start)
    {
        int b = FullBoard;
        int Last = Math::Max(1, Cache.Players[b] - 19);
        FullStart = Math::Clamp(Start, 1, Last);
        FullShown = 0;
        RowIds.Empty();
        Say(FullTitle, Cache.Titles[b]);
        int People = Cache.Players[b];
        int R = Cache.Rank[b];
        FString Sub = f"{People} players";
        if (R > 0)
        {
            FString Mine = Clock(Cache.Score[b]);
            Sub = f"{People} players     you: #{R}  {Mine}";
        }
        Say(FullSub, Sub);
        for (int i = 0; i < 20; i++)
        {
            Say(RowRank[i], "");
            Say(RowName[i], i == 0 ? "reading..." : "");
            Say(RowTime[i], "");
            Say(RowGap[i], "");
            RowMark[i].SetVisibility(ESlateVisibility::Collapsed);
        }
        DrawMaps();
        Asked++;
        FString Id = Cache.Ids[b];
        int From = FullStart;
        int To = FullStart + 19;
        FVholumeDownloadBytesDelegate Got;
        Got.BindUFunction(this, n"GotPage");
        VholumeHttp::DownloadBytesFromUrl(Asked, f"https://steamcommunity.com/stats/4131730/leaderboards/{Id}/?xml=1&start={From}&end={To}", Got);
    }

    UFUNCTION()
    void GotPage(int64 RequestId, bool bSuccess, const TArray<uint8>& Bytes)
    {
        if (RequestId != Asked || Cache == nullptr)
            return;
        if (!bSuccess)
        {
            Say(RowName[0], "Steam could not be reached.");
            return;
        }
        FString Me = MyKey();
        int MyTime = MineMs(FullBoard);
        TArray<FString> Parts = String::ParseIntoArray(GhostReplayFile::BytesToString(Bytes), "<entry>", true);
        int Row = 0;
        RowIds.Empty();
        for (int i = 1; i < Parts.Num() && Row < 20; i++)
        {
            FString Line = Parts[i].Replace("<steamid>", "").Replace("</steamid><score>", "|").Replace("</score><rank>", "|").Replace("</rank>", "|");
            TArray<FString> F = String::ParseIntoArray(Line, "|", true);
            if (F.Num() < 3)
                continue;
            FSIK_SteamId Who = USIK_SharedFile::ConvertInt64ToSteamId(String::Conv_StringToInt64(F[0]));
            SIK_Friends::RequestUserInfo(Who, true);
            RowIds.Add(Who);
            int Time = String::Conv_StringToInt(F[1]);
            FString Place = F[2];
            Say(RowRank[Row], f"#{Place}");
            Say(RowTime[Row], Clock(Time));
            bool bMe = F[0] == Me;
            RowMark[Row].SetVisibility(bMe ? ESlateVisibility::HitTestInvisible : ESlateVisibility::Collapsed);
            if (bMe)
                Say(RowGap[Row], "you");
            else if (MyTime > 0)
            {
                FString Gap0 = Short(Math::Abs(MyTime - Time));
                Say(RowGap[Row], Time < MyTime ? f"{Gap0} ahead" : f"{Gap0} behind");
            }
            Row++;
        }
        FullShown = Row;
        if (Row == 0)
            Say(RowName[0], "No entries here.");
        NameClock = 1.0;
    }

    // Steam fetches names a moment after they are asked for.
    void DrawNames()
    {
        for (int i = 0; i < FullShown && i < RowIds.Num(); i++)
            Say(RowName[i], SIK_Friends::GetFriendPersonaName(RowIds[i]));
    }

    void FullPick(int i)
    {
        int n = MapPage * 16 + i;
        if (Cache == nullptr || n >= MapList.Num())
            return;
        FullBoard = MapList[n];
        FullGo(1);
    }

    void FullShow(int Filter)
    {
        FullFilter = Filter;
        MapPage = 0;
        FullMapList();
        DrawMaps();
    }

    // ---- points standings ----------------------------------------------------------------------

    int PointsFor(int Place)
    {
        if (Place <= 10)
        {
            if (Place == 1) return 100;
            if (Place == 2) return 70;
            if (Place == 3) return 50;
            return 60 - Place * 5;      // 4th 40 down to 10th 10
        }
        if (!bDeep || Place > 200)
            return 0;
        if (Place <= 20) return 8;
        if (Place <= 50) return 5;
        if (Place <= 100) return 3;
        return 1;
    }

    // "" when the game is not signed in to Steam (a real id is 17 digits).
    FString LiveKey()
    {
        int64 MyId = USIK_SharedFile::ConvertSteamIdToInt64(SIK_User::GetSteamIdPure());
        FString Id = f"{MyId}";
        return Id.Len() == 17 ? Id : "";
    }

    FString MyKey()
    {
        FString Live = LiveKey();
        if (Live != "")
            return Live;
        return Cache != nullptr ? Cache.Me : "";
    }

    bool WholeGame(int b)
    {
        return Cache.Names[b] == "vholume_main" || Cache.Names[b] == "vholume_bside";
    }

    // Adds up every level board. Your new PBs are slotted in where Steam will put them.
    void Tally()
    {
        Who0.Empty();
        Sum.Empty();
        Firsts.Empty();
        Thirds.Empty();
        Tenths.Empty();
        Standing.Empty();
        MyStanding = -1;
        if (Cache == nullptr || Cache.Who.Num() != Cache.Names.Num())
            return;
        TMap<FString, int> Index;
        FString Me = MyKey();
        for (int b = 0; b < Cache.Names.Num(); b++)
        {
            if (WholeGame(b) || Cache.Who[b] == "")
                continue;
            TArray<FString> Ids = String::ParseIntoArray(Cache.Who[b], ",", true);
            if (Cache.Fresh[b] == 1)
            {
                TArray<FString> Times = String::ParseIntoArray(Cache.Times[b], ",", true);
                TArray<FString> Moved;
                bool bPlaced = false;
                for (int i = 0; i < Ids.Num(); i++)
                {
                    if (!bPlaced && i < Times.Num() && String::Conv_StringToInt(Times[i]) > Cache.Score[b])
                    {
                        Moved.Add(Me);
                        bPlaced = true;
                    }
                    if (Ids[i] != Me)
                        Moved.Add(Ids[i]);
                }
                if (!bPlaced)
                    Moved.Add(Me);
                Ids = Moved;
            }
            for (int i = 0; i < Ids.Num() && i < 200; i++)
            {
                int Place = i + 1;
                int Worth = PointsFor(Place);
                if (Worth == 0)
                    break;
                int n = 0;
                if (!Index.Find(Ids[i], n))
                {
                    n = Who0.Num();
                    Index.Add(Ids[i], n);
                    Who0.Add(Ids[i]);
                    Sum.Add(0);
                    Firsts.Add(0);
                    Thirds.Add(0);
                    Tenths.Add(0);
                }
                Sum[n] = Sum[n] + Worth;
                if (Place == 1)
                    Firsts[n] = Firsts[n] + 1;
                if (Place <= 3)
                    Thirds[n] = Thirds[n] + 1;
                if (Place <= 10)
                    Tenths[n] = Tenths[n] + 1;
            }
        }
        // order by points: count how many have each total, then drop each player into their slot
        int Top = 0;
        for (int n = 0; n < Sum.Num(); n++)
            Top = Math::Max(Top, Sum[n]);
        TArray<int> Slot;
        for (int s = 0; s <= Top; s++)
            Slot.Add(0);
        for (int n = 0; n < Sum.Num(); n++)
            Slot[Sum[n]] = Slot[Sum[n]] + 1;
        int Next = 0;
        for (int s = Top; s >= 0; s--)
        {
            int Count = Slot[s];
            Slot[s] = Next;
            Next += Count;
        }
        for (int n = 0; n < Sum.Num(); n++)
            Standing.Add(0);
        for (int n = 0; n < Sum.Num(); n++)
        {
            Standing[Slot[Sum[n]]] = n;
            Slot[Sum[n]] = Slot[Sum[n]] + 1;
        }
        for (int i = 0; i < Standing.Num(); i++)
        {
            if (Who0[Standing[i]] == Me)
                MyStanding = i;
        }
    }

    // Tied totals share a place.
    int SharedPlace(int i)
    {
        int At = i;
        while (At > 0 && Sum[Standing[At - 1]] == Sum[Standing[i]])
            At--;
        return At + 1;
    }

    void DrawPoints()
    {
        for (int i = 0; i < 2; i++)
            Paint(PointsTabs[i], (i == 1) == bDeep ? C(8) : C(9));
        Say(PointsSub, bDeep
            ? "1st 100 down to 10th 10, then 11-20: 8, 21-50: 5, 51-100: 3, 101-200: 1. Levels only, whole-game boards not counted."
            : "Top ten of each level: 100, 70, 50, 40, 35, 30, 25, 20, 15, 10. Whole-game boards not counted.");
        PIds.Empty();
        for (int i = 0; i < 20; i++)
        {
            int k = PointsStart + i;
            bool bHave = k < Standing.Num();
            Say(PRank[i], "");
            Say(PName[i], "");
            Say(PScore[i], "");
            Say(PWins[i], "");
            Say(PPods[i], "");
            Say(PTens[i], "");
            PRowMark[i].SetVisibility(ESlateVisibility::Collapsed);
            if (!bHave)
                continue;
            int n = Standing[k];
            int Place = SharedPlace(k);
            int S = Sum[n];
            int W = Firsts[n];
            int Pd = Thirds[n];
            int Tn = Tenths[n];
            Say(PRank[i], f"#{Place}");
            Say(PScore[i], f"{S}");
            Say(PWins[i], f"{W}");
            Say(PPods[i], f"{Pd}");
            Say(PTens[i], f"{Tn}");
            FSIK_SteamId Id = USIK_SharedFile::ConvertInt64ToSteamId(String::Conv_StringToInt64(Who0[n]));
            SIK_Friends::RequestUserInfo(Id, true);
            PIds.Add(Id);
            if (k == MyStanding)
                PRowMark[i].SetVisibility(ESlateVisibility::HitTestInvisible);
        }
        if (Standing.Num() == 0)
            Say(PName[0], "Reading the boards...");
        if (MyStanding >= 0)
        {
            int n = Standing[MyStanding];
            int Place = SharedPlace(MyStanding);
            int S = Sum[n];
            int W = Firsts[n];
            int Pd = Thirds[n];
            int Tn = Tenths[n];
            int All = Standing.Num();
            Say(YouLine, f"#{Place} of {All}     {S} points");
            Say(YouCounts, f"{W} WRs     {Pd} podiums     {Tn} top 10s");
        }
        else
        {
            Say(YouLine, "No points yet");
            Say(YouCounts, bDeep ? "A top 200 place on any level scores." : "A top 10 place on any level scores.");
        }
        DrawGains();
        NameClock = 1.0;
    }

    // The next place up that is worth more, on every level you have a time for; cheapest per point first.
    void DrawGains()
    {
        TArray<int> Boards;
        TArray<int> Costs;
        TArray<int> Worths;
        TArray<int> Goals;
        TArray<int> Keys;
        for (int b = 0; b < Cache.Names.Num(); b++)
        {
            if (WholeGame(b) || Cache.Have[b] == 0 || IsRough(b))
                continue;
            int Mine = MineMs(b);
            if (Mine <= 0)
                continue;
            int R = Cache.Rank[b];
            int Goal = 0;
            if (R > 1 && R <= 10)
                Goal = R - 1;
            else if (R != 1)
            {
                if (!bDeep || (R > 10 && R <= 20))
                    Goal = 10;
                else if (R > 20 && R <= 50)
                    Goal = 20;
                else if (R > 50 && R <= 100)
                    Goal = 50;
                else if (R > 100)
                    Goal = 100;
                else
                    Goal = 200;
            }
            if (Goal == 0)
                continue;
            TArray<FString> Times = String::ParseIntoArray(Cache.Times[b], ",", true);
            if (Goal > Times.Num())
                continue;
            int Cost = Mine - String::Conv_StringToInt(Times[Goal - 1]) + 1;
            int Worth = PointsFor(Goal) - (R > 0 ? PointsFor(R) : 0);
            if (Cost <= 0 || Worth <= 0)
                continue;
            int K = Math::FloorToInt((Cost * 1.0) / Worth);
            int At = 0;
            while (At < Keys.Num() && Keys[At] <= K)
                At++;
            Keys.Insert(K, At);
            Boards.Insert(b, At);
            Costs.Insert(Cost, At);
            Worths.Insert(Worth, At);
            Goals.Insert(Goal, At);
        }
        for (int i = 0; i < 14; i++)
        {
            bool bHave = i < Boards.Num();
            Say(Gain[i], "");
            Say(GainCut[i], "");
            Say(GainPts[i], "");
            if (!bHave)
                continue;
            FString Map = Cache.Titles[Boards[i]];
            int Goal = Goals[i];
            FString Cut = Short(Costs[i]);
            int W = Worths[i];
            Say(Gain[i], f"{Map}  to #{Goal}");
            Say(GainCut[i], Cut);
            Say(GainPts[i], f"+{W}");
        }
        if (Boards.Num() == 0)
            Say(Gain[0], "Nothing to suggest yet.");
    }

    void DrawPointNames()
    {
        for (int i = 0; i < PIds.Num() && i < 20; i++)
            Say(PName[i], SIK_Friends::GetFriendPersonaName(PIds[i]));
    }

    void BuildPoints()
    {
        Points = Centred();
        UImage Back0 = Rect(Points, C(0), 0, 0, 1640, 940);
        Back0.SetVisibility(ESlateVisibility::Visible);
        Text(Points, "Points", 26, C(8), 40, 30);
        PointsTabs.Add(Text(Points, "Top 10", 14, C(8), 50, 104));
        UButton Ten = Button(Points, 40, 96, 130, 44);
        Ten.OnClicked.AddUFunction(this, n"PointsTen");
        PointsTabs.Add(Text(Points, "Top 200", 14, C(8), 196, 104));
        UButton Two = Button(Points, 186, 96, 140, 44);
        Two.OnClicked.AddUFunction(this, n"PointsDeep");
        PointsSub = Text(Points, "", 11, C(9), 360, 112);

        Rect(Points, C(1), 40, 152, 960, 670);
        Text(Points, "Place", 11, C(3), 60, 164);
        Text(Points, "Player", 11, C(3), 170, 164);
        Text(Points, "Points", 11, C(3), 640, 164);
        Text(Points, "WRs", 11, C(3), 750, 164);
        Text(Points, "Podiums", 11, C(3), 820, 164);
        Text(Points, "Top 10s", 11, C(3), 920, 164);
        for (int i = 0; i < 20; i++)
        {
            float Y = 192 + i * 31;
            PRowMark.Add(Rect(Points, Faded(C(4), 0.25), 50, Y - 3, 940, 30));
            PRank.Add(Text(Points, "", 12, C(2), 60, Y));
            PName.Add(Text(Points, "", 12, C(2), 170, Y));
            PScore.Add(Text(Points, "", 12, C(4), 640, Y));
            PWins.Add(Text(Points, "", 12, C(2), 750, Y));
            PPods.Add(Text(Points, "", 12, C(2), 820, Y));
            PTens.Add(Text(Points, "", 12, C(2), 920, Y));
        }

        Rect(Points, C(1), 1030, 152, 570, 670);
        Text(Points, "You", 11, C(3), 1052, 164);
        YouLine = Text(Points, "", 20, C(2), 1052, 190);
        YouCounts = Text(Points, "", 12, C(2), 1052, 232);
        Text(Points, "Easiest points to gain", 14, C(4), 1052, 286);
        for (int i = 0; i < 14; i++)
        {
            float Y = 326 + i * 34;
            Gain.Add(Text(Points, "", 11, C(2), 1052, Y));
            GainCut.Add(Text(Points, "", 11, C(3), 1440, Y));
            GainPts.Add(Text(Points, "", 11, C(4), 1545, Y));
        }

        UButton Top = Labelled(Points, "Top", 40, 840, 120, 50);
        Top.OnClicked.AddUFunction(this, n"PointsTop");
        UButton Up = Labelled(Points, "- 20", 170, 840, 120, 50);
        Up.OnClicked.AddUFunction(this, n"PointsUp");
        UButton Down = Labelled(Points, "+ 20", 300, 840, 120, 50);
        Down.OnClicked.AddUFunction(this, n"PointsDown");
        UButton Me = Labelled(Points, "My place", 430, 840, 170, 50);
        Me.OnClicked.AddUFunction(this, n"PointsMe");
        UButton Out = Labelled(Points, "Back", 1462, 840, 138, 50);
        Out.OnClicked.AddUFunction(this, n"PointsClose");
        Points.SetVisibility(ESlateVisibility::Collapsed);
    }

    void PointsShow(bool bWide)
    {
        bDeep = bWide;
        PointsStart = 0;
        Tally();
        Points.SetVisibility(ESlateVisibility::SelfHitTestInvisible);
        if (Cache != nullptr)
            DrawPoints();
    }

    void PointsGo(int Start)
    {
        PointsStart = Math::Clamp(Start, 0, Math::Max(0, Standing.Num() - 20));
        DrawPoints();
    }

    // ---- buttons -------------------------------------------------------------------------------

    void Choose(int Filter, int Mode)
    {
        if (Cache == nullptr)
            return;
        if (Filter >= 0)
            Cache.Filter = Filter;
        if (Mode >= 0)
            Cache.SortMode = Mode;
        Page = 0;
        Appear = 0;
        Gameplay::SaveGameToSlot(Cache, "VhLbCache2", 0);
        Sort();
        Draw();
    }

    void UseDesign(int D, int L)
    {
        Look = D;
        Level = L;
        if (Cache != nullptr)
        {
            Cache.Design = D;
            Cache.Level = L;
            Gameplay::SaveGameToSlot(Cache, "VhLbCache2", 0);
        }
        Fill();
        Appear = 0;
        Draw();
    }

    UFUNCTION() void BtnDesign()
    {
        Menu.SetVisibility(Menu.GetVisibility() == ESlateVisibility::Collapsed ? ESlateVisibility::SelfHitTestInvisible : ESlateVisibility::Collapsed);
    }
    UFUNCTION() void BtnClose() { SetVisibility(ESlateVisibility::Collapsed); }
    UFUNCTION() void BtnFull() { FullOpen(-1); }
    UFUNCTION() void DetailFull() { Detail.SetVisibility(ESlateVisibility::Collapsed); FullOpen(DetailMap); }
    UFUNCTION() void FullClose() { Full.SetVisibility(ESlateVisibility::Collapsed); }
    UFUNCTION() void FullAll() { FullShow(0); }
    UFUNCTION() void FullMain() { FullShow(1); }
    UFUNCTION() void FullB() { FullShow(2); }
    UFUNCTION() void MapsUp() { MapPage = Math::Max(0, MapPage - 1); DrawMaps(); }
    UFUNCTION() void MapsDown() { MapPage = Math::Min(Math::FloorToInt((MapList.Num() - 1) / 16.0), MapPage + 1); DrawMaps(); }
    UFUNCTION() void Map0() { FullPick(0); }
    UFUNCTION() void Map1() { FullPick(1); }
    UFUNCTION() void Map2() { FullPick(2); }
    UFUNCTION() void Map3() { FullPick(3); }
    UFUNCTION() void Map4() { FullPick(4); }
    UFUNCTION() void Map5() { FullPick(5); }
    UFUNCTION() void Map6() { FullPick(6); }
    UFUNCTION() void Map7() { FullPick(7); }
    UFUNCTION() void Map8() { FullPick(8); }
    UFUNCTION() void Map9() { FullPick(9); }
    UFUNCTION() void Map10() { FullPick(10); }
    UFUNCTION() void Map11() { FullPick(11); }
    UFUNCTION() void Map12() { FullPick(12); }
    UFUNCTION() void Map13() { FullPick(13); }
    UFUNCTION() void Map14() { FullPick(14); }
    UFUNCTION() void Map15() { FullPick(15); }
    UFUNCTION() void FullTop() { FullGo(1); }
    UFUNCTION() void FullBack200() { FullGo(FullStart - 200); }
    UFUNCTION() void FullBack20() { FullGo(FullStart - 20); }
    UFUNCTION() void FullOn20() { FullGo(FullStart + 20); }
    UFUNCTION() void FullOn200() { FullGo(FullStart + 200); }
    UFUNCTION() void FullMe() { if (Cache.Rank[FullBoard] > 0) FullGo(Cache.Rank[FullBoard] - 9); }
    UFUNCTION() void BtnPoints() { PointsShow(bDeep); }
    UFUNCTION() void PointsTen() { PointsShow(false); }
    UFUNCTION() void PointsDeep() { PointsShow(true); }
    UFUNCTION() void PointsTop() { PointsGo(0); }
    UFUNCTION() void PointsUp() { PointsGo(PointsStart - 20); }
    UFUNCTION() void PointsDown() { PointsGo(PointsStart + 20); }
    UFUNCTION() void PointsMe() { if (MyStanding >= 0) PointsGo(MyStanding - 9); }
    UFUNCTION() void PointsClose() { Points.SetVisibility(ESlateVisibility::Collapsed); }
    UFUNCTION() void BtnBack() { Detail.SetVisibility(ESlateVisibility::Collapsed); }
    UFUNCTION() void BtnPrev() { Page--; Appear = 0; Draw(); }
    UFUNCTION() void BtnNext() { Page++; Appear = 0; Draw(); }
    UFUNCTION() void BtnRefresh() { if (!bLoading) { Fetch(); Draw(); } }
    UFUNCTION() void FilterAll() { Choose(0, -1); }
    UFUNCTION() void FilterMain() { Choose(1, -1); }
    UFUNCTION() void FilterB() { Choose(2, -1); }
    UFUNCTION() void SortRun() { Choose(-1, 0); }
    UFUNCTION() void SortClosest() { Choose(-1, 1); }
    UFUNCTION() void SortBest() { Choose(-1, 2); }
    UFUNCTION() void SortWorst() { Choose(-1, 3); }
    UFUNCTION() void SortNone() { Choose(-1, 4); }
    UFUNCTION() void Card0() { PlayCard(0); }
    UFUNCTION() void Info0() { ShowCard(0); }
    UFUNCTION() void Card1() { PlayCard(1); }
    UFUNCTION() void Info1() { ShowCard(1); }
    UFUNCTION() void Card2() { PlayCard(2); }
    UFUNCTION() void Info2() { ShowCard(2); }
    UFUNCTION() void Card3() { PlayCard(3); }
    UFUNCTION() void Info3() { ShowCard(3); }
    UFUNCTION() void Card4() { PlayCard(4); }
    UFUNCTION() void Info4() { ShowCard(4); }
    UFUNCTION() void Card5() { PlayCard(5); }
    UFUNCTION() void Info5() { ShowCard(5); }
    UFUNCTION() void Card6() { PlayCard(6); }
    UFUNCTION() void Info6() { ShowCard(6); }
    UFUNCTION() void Card7() { PlayCard(7); }
    UFUNCTION() void Info7() { ShowCard(7); }
    UFUNCTION() void Card8() { PlayCard(8); }
    UFUNCTION() void Info8() { ShowCard(8); }
    UFUNCTION() void Card9() { PlayCard(9); }
    UFUNCTION() void Info9() { ShowCard(9); }
    UFUNCTION() void Card10() { PlayCard(10); }
    UFUNCTION() void Info10() { ShowCard(10); }
    UFUNCTION() void Card11() { PlayCard(11); }
    UFUNCTION() void Info11() { ShowCard(11); }
    UFUNCTION() void Card12() { PlayCard(12); }
    UFUNCTION() void Info12() { ShowCard(12); }
    UFUNCTION() void Card13() { PlayCard(13); }
    UFUNCTION() void Info13() { ShowCard(13); }
    UFUNCTION() void Card14() { PlayCard(14); }
    UFUNCTION() void Info14() { ShowCard(14); }
    UFUNCTION() void Card15() { PlayCard(15); }
    UFUNCTION() void Info15() { ShowCard(15); }
    UFUNCTION() void Pick0() { UseDesign(0, Level); }
    UFUNCTION() void Pick1() { UseDesign(1, Level); }
    UFUNCTION() void Pick2() { UseDesign(2, Level); }
    UFUNCTION() void Pick3() { UseDesign(3, Level); }
    UFUNCTION() void Pick4() { UseDesign(4, Level); }
    UFUNCTION() void Pick5() { UseDesign(5, Level); }
    UFUNCTION() void Pick6() { UseDesign(6, Level); }
    UFUNCTION() void Pick7() { UseDesign(7, Level); }
    UFUNCTION() void Pick8() { UseDesign(8, Level); }
    UFUNCTION() void Pick9() { UseDesign(9, Level); }
    UFUNCTION() void Pick10() { UseDesign(10, Level); }
    UFUNCTION() void BtnOverdrive() { UseDesign(Look, Level == 2 ? 0 : 2); }
}

// ---- the LEADERBOARDS entry in the main menu -----------------------------------------------------
// A copy of one of the game's own menu entries, added under the others (the same way Shuffle% adds its own).

UCLASS()
class UVhBoardSubsystem : UScriptWorldSubsystem
{
    UUserWidget InjectedMenu;
    UUserWidget Entry;
    UVhBoardPage Page;

    UFUNCTION(BlueprintOverride)
    void OnWorldBeginPlay()
    {
        if (Gameplay::GetCurrentLevelName(true).Contains("MainMenu"))
            System::SetTimer(this, n"VhbPoll", 0.5, true);
    }

    UFUNCTION()
    void VhbPoll()
    {
        TArray<UUserWidget> Menus;
        Widget::GetAllWidgetsOfClass(Menus, UUserWidget::StaticClass(), false);
        for (int i = 0; i < Menus.Num(); i++)
        {
            UUserWidget Menu = Menus[i];
            if (Menu == nullptr || Menu == InjectedMenu)
                continue;
            if (!Menu.GetClass().GetName().ToString().Contains("MainMenu"))
                continue;
            if (Inject(Menu))
                InjectedMenu = Menu;
        }
    }

    UFUNCTION()
    void OnBoardsClicked()
    {
        if (Page == nullptr)
        {
            APlayerController PC = Gameplay::GetPlayerController(0);
            Page = Cast<UVhBoardPage>(WidgetBlueprint::CreateWidget(TSubclassOf<UUserWidget>(UVhBoardPage::StaticClass()), PC));
            if (Page == nullptr)
                return;
            Page.Build();
            Page.AddToViewport(500);
        }
        Page.Open();
    }

    bool Inject(UUserWidget Menu)
    {
        TArray<UWidget> All;
        Menu.GetAllWidgets(All);
        UUserWidget Template = FindTemplate(All);
        if (Template == nullptr)
            return false;
        UPanelWidget Container = Template.GetParent();
        if (Container == nullptr)
            return false;
        for (int i = 0; i < Container.GetChildrenCount(); i++)
        {
            if (LabelOf(Container.GetChildAt(i)).ToUpper() == "LEADERBOARDS")
                return true;
        }
        Entry = WidgetBlueprint::CreateWidget(TSubclassOf<UUserWidget>(Template.GetClass()), Gameplay::GetPlayerController(0));
        if (Entry == nullptr)
            return false;
        TArray<UWidget> Inner;
        Entry.GetAllWidgets(Inner);
        for (int i = 0; i < Inner.Num(); i++)
        {
            UTextBlock T = Cast<UTextBlock>(Inner[i]);
            if (T != nullptr)
                T.SetText(FText::FromString("LEADERBOARDS"));
            UButton B = Cast<UButton>(Inner[i]);
            if (B != nullptr)
                B.OnClicked.AddUFunction(this, n"OnBoardsClicked");
        }
        UVerticalBoxSlot Src = Cast<UVerticalBoxSlot>(Template.Slot);
        UVerticalBoxSlot Dst = Cast<UVerticalBoxSlot>(Container.AddChild(Entry));
        if (Src != nullptr && Dst != nullptr)
        {
            Dst.SetPadding(Src.Padding);
            Dst.SetHorizontalAlignment(Src.HorizontalAlignment);
            Dst.SetVerticalAlignment(Src.VerticalAlignment);
            Dst.SetSize(Src.Size);
        }
        return true;
    }

    // The menu's own list: the vertical box with four or more shown entries of one class; use its last one.
    UUserWidget FindTemplate(TArray<UWidget> All)
    {
        UUserWidget Best;
        int BestCount = 0;
        for (int i = 0; i < All.Num(); i++)
        {
            UVerticalBox Box = Cast<UVerticalBox>(All[i]);
            if (Box == nullptr)
                continue;
            int Count = Box.GetChildrenCount();
            for (int c = 0; c < Count; c++)
            {
                UUserWidget First = Cast<UUserWidget>(Box.GetChildAt(c));
                if (First == nullptr || !Visible(First))
                    continue;
                TArray<UUserWidget> Same;
                for (int k = 0; k < Count; k++)
                {
                    UUserWidget Other = Cast<UUserWidget>(Box.GetChildAt(k));
                    if (Other == nullptr || !Visible(Other) || Other.GetClass() != First.GetClass())
                        continue;
                    if (LabelOf(Other).TrimStartAndEnd().IsEmpty())
                        continue;
                    Same.Add(Other);
                }
                if (Same.Num() >= 4 && Same.Num() > BestCount)
                {
                    BestCount = Same.Num();
                    Best = Same[Same.Num() - 1];
                }
                break;
            }
        }
        return Best;
    }

    bool Visible(UWidget Item)
    {
        ESlateVisibility Vis = Item.GetVisibility();
        return Vis != ESlateVisibility::Collapsed && Vis != ESlateVisibility::Hidden;
    }

    FString LabelOf(UWidget Item)
    {
        UUserWidget User = Cast<UUserWidget>(Item);
        if (User == nullptr)
            return "";
        TArray<UWidget> Inner;
        User.GetAllWidgets(Inner);
        for (int i = 0; i < Inner.Num(); i++)
        {
            UTextBlock T = Cast<UTextBlock>(Inner[i]);
            if (T != nullptr)
                return T.GetText().ToString();
        }
        return "";
    }
}
