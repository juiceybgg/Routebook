// ROUTEBOOK v3 - in-game routes, checkpoints, splits and run history for VHOLUME.
//
// Per map: routes (sets of numbered checkpoints) and every attempt you make.
// Checkpoints: the path moved each frame is swept against each checkpoint sphere, so fast movement cannot skip
// a small one, and the time is the IL clock interpolated to the exact moment the path enters the sphere.
// Checkpoints count in order; a later one only counts if the earlier ones were really missed (they stay -1).
// Three totals:
//   PB       - fastest completed run.
//   SoB      - sum of best sections from ANY attempt (restarted runs included), updated live as you set them.
//   SoB runs - sum of best sections taken from completed runs only (what your finished runs have shown).
// A section only counts when both of its ends were hit. Moving/adding/removing checkpoints starts a new layout:
// old runs no longer count for it (no automatic moving - a near miss is reported so you can move it yourself).
// Reads only: player position, the game's IL clock and its completion records. The game is never touched.
//
// F6 opens the menu.  Data: SaveGames/VhRoutesV4_<map>.sav (+ VhRouteSettingsV4.sav, VhRouteHistoryV4.sav)

const FString VHR_VERSION = "3.17.1";
const float32 VHR_HUD_MARKER = 0.996;
const int VHR_MAX_TRACES = 60;          // completed runs that keep their full path (plus PB/reference runs)
const int VHR_MAX_RUNS = 1500;         // saved runs cap: over it the oldest unprotected run is dropped
const int VHR_HISTORY_MIN = 1000;       // Settings > History lines kept (floor)
const int VHR_HISTORY_MAX = 3000;       // ceiling: the per-attempt save cost grows with this
const int VHR_HISTORY_STEP = 250;       // 1000, 1250, ... 3000
const int VHR_ROWS = 22;
const float32 VHR_MENU_W = 1680;
const float32 VHR_MENU_H = 920;
const float32 VHR_RIGHT_X = 990;
const float32 VHR_ROW_Y = 132;
const float32 VHR_ROW_H = 27;
const int VHR_TEXT = 12;
const int VHR_BTN_N = 7;                 // clickable buttons along the bottom of the menu
const float32 VHR_BTN_Y = 790;
const float32 VHR_BTN_W = 222;
const float32 VHR_BTN_H = 34;
const float32 VHR_BTN_GAP = 236;
// Shared ghost index tiers (same values as the kit: a const declared in another file is not visible here).
const int RB_TIER_KEPT = 0;
const int RB_TIER_LOCAL = 1;
const int RB_TIER_DOWNLOADED = 2;
const int RB_TIER_INBOX = 3;

namespace VhrTab
{
    const int Runs = 0;
    const int Map = 1;
    const int Stats = 2;
    const int Settings = 3;
    const int All = 4;                 // "Everything" layout only
    const int Count = 5;
    const int Routes = 99;             // no tab any more: routes are managed on the MAP tab
}

namespace VhrTheme
{
    const int Count = 5;
    FLinearColor Accent(int Theme)
    {
        if (Theme == 1) return FLinearColor(0.25, 0.85, 1.0, 1);
        if (Theme == 2) return FLinearColor(1.0, 0.35, 0.8, 1);
        if (Theme == 3) return FLinearColor(0.4, 1.0, 0.45, 1);
        if (Theme == 4) return FLinearColor(0.92, 0.92, 0.92, 1);
        return FLinearColor(1.0, 0.72, 0.15, 1);
    }
    FString Name(int Theme)
    {
        if (Theme == 1) return "Cyan";
        if (Theme == 2) return "Magenta";
        if (Theme == 3) return "Green";
        if (Theme == 4) return "Mono";
        return "Amber";
    }
}

FLinearColor VhrGreen() { return FLinearColor(0.15, 0.95, 0.3, 1); }
FLinearColor VhrRed() { return FLinearColor(1.0, 0.42, 0.36, 1); }
FLinearColor VhrGold() { return FLinearColor(1.0, 0.78, 0.0, 1); }
FLinearColor VhrWhite() { return FLinearColor(0.92, 0.92, 0.92, 1); }
FLinearColor VhrGrey() { return FLinearColor(0.55, 0.55, 0.58, 1); }

USTRUCT()
struct FVhRoute
{
    UPROPERTY()
    int Id = -1;                      // stable id: runs match by it, never by the name
    UPROPERTY()
    FString Name;
    UPROPERTY()
    bool bAuto = true;                 // gates cut from the reference run (10 equal sections)
    UPROPERTY()
    float32 GateRadius = 350.0;
    UPROPERTY()
    TArray<FVector> Gates;             // numbered in route order; the finish is implicit
    UPROPERTY()
    int RefRunId = -1;
    UPROPERTY()
    int LayoutVersion = 0;          // bumped whenever gates change; invalidates old golds/PB
    // Worked out from the runs (Retime):
    UPROPERTY()
    float64 PbTime = 0;
    UPROPERTY()
    int PbRunId = -1;
    UPROPERTY()
    TArray<float64> PbSplits;          // cumulative, gates then finish
    UPROPERTY()
    TArray<float64> Golds;             // best per section, from any attempt (restarts included)
    UPROPERTY()
    TArray<int> GoldRunIds;            // -1 none, -2 set live by the attempt in progress
    UPROPERTY()
    TArray<float64> RunGolds;          // best per section, from completed runs only
    UPROPERTY()
    TArray<int> RunGoldRunIds;
    // Measured spans between consecutive HIT points of a run. Point 0 = start, point n = end of section n
    // (checkpoint n, or the finish for the last one). A span over a missed checkpoint covers several sections,
    // so a run that misses one still contributes everything it actually measured.
    UPROPERTY()
    TArray<int> SpanFrom;
    UPROPERTY()
    TArray<int> SpanTo;
    UPROPERTY()
    TArray<float64> SpanBest;          // fastest, any attempt (-1 = none)
    UPROPERTY()
    TArray<float64> SpanRunBest;       // fastest, completed runs only (-1 = none)
    UPROPERTY()
    TArray<int> SpanBestId;            // run id holding SpanBest (-1 none, -2 live attempt)
    UPROPERTY()
    TArray<int> SpanRunBestId;         // run id holding SpanRunBest (-1 none)
}

USTRUCT()
struct FVhRun
{
    UPROPERTY()
    int Id = 0;
    UPROPERTY()
    int RouteId = -1;                 // route this run was made on (-1 = saved before route ids)
    UPROPERTY()
    FString Route;
    UPROPERTY()
    FString Outcome;                   // Completed / Restarted / Left
    UPROPERTY()
    float64 Time = 0;
    UPROPERTY()
    FString Utc;
    UPROPERTY()
    TArray<float64> Splits;            // against the route as it was at the time
    UPROPERTY()
    TArray<FVector> Points;            // path, ~10 per second of IL time (completed runs)
    UPROPERTY()
    TArray<float64> Times;
    UPROPERTY()
    int LayoutVersion = 0;          // layout of the route when this run was recorded
    UPROPERTY()
    FString Who;                    // Outcome "Ghost": the player of a downloaded ghost
    UPROPERTY()
    FString Src;                    // Outcome "Ghost": the ghost's run id (so it is imported once)
    UPROPERTY()
    FString Note;                   // short note typed by the player (N on the RUNS page)
}

UCLASS()
class UVhRouteData : USaveGame
{
    UPROPERTY()
    FString Map;
    UPROPERTY()
    int Active = 0;
    UPROPERTY()
    int NextRunId = 1;
    UPROPERTY()
    int NextRouteId = 1;
    UPROPERTY()
    TArray<FVhRoute> Routes;
    UPROPERTY()
    TArray<FVhRun> Runs;
    // Lifetime counters for this map (Runs can be deleted or pruned, so they are kept separately).
    UPROPERTY()
    int Counted = 0;                   // 0 = counters not filled from the saved runs yet
    UPROPERTY()
    int TotalAttempts = 0;             // finished + restarted/left
    UPROPERTY()
    int TotalResets = 0;               // restarted/left
}

UCLASS()
class UVhRouteSettings : USaveGame
{
    UPROPERTY()
    bool bMarkers = true;
    UPROPERTY()
    bool bNumbers = true;
    UPROPERTY()
    bool bHud = true;
    UPROPERTY()
    int Theme = 0;
    UPROPERTY()
    bool bMiniMap = true;
    UPROPERTY()
    bool bRadius = false;              // ring of dots showing each checkpoint's trigger radius in the world
    UPROPERTY()
    bool bMiniFit = false;             // minimap zoomed out to fit the whole route instead of following the player
    // What the split HUD shows (only used while bHud is on). Old saves load these as true.
    UPROPERTY()
    bool bHudDelta = true;             // the +/- split line
    UPROPERTY()
    bool bHudNotice = true;            // short messages (new PB, missed checkpoint, ...)
    UPROPERTY()
    bool bHudRoute = true;             // route name and number of sections
    UPROPERTY()
    bool bHudCp = true;                // next checkpoint and distance
    UPROPERTY()
    bool bHudPb = true;
    UPROPERTY()
    bool bHudSob = true;
    UPROPERTY()
    bool bHudSobRuns = true;
    UPROPERTY()
    bool bHudBpt = true;
    UPROPERTY()
    bool bHudBoard = true;             // leaderboard place and the time to the next bracket (from Steam's public page)
    UPROPERTY()
    int AttemptMode = 1;               // attempts + resets counter: 0 off, 1 total (this map, all time), 2 session (since this map was loaded)
    UPROPERTY()
    int Look = 3;                     // 0 Classic, 1 Chill, 2 Matrix, 3 Neon, 4 Chaos
    UPROPERTY()
    int Layout = 0;                    // 0 Basic tabs, 1 Everything (adds the ALL page, opens on it)
    UPROPERTY()
    bool bKeepFailed = true;           // keep the path of restarted / abandoned attempts too (newest VHR_MAX_TRACES)
    UPROPERTY()
    int CompareMode = 0;               // what times are compared with: 0 PB, 1 SoB (any attempt), 2 SoB (finished runs)
    UPROPERTY()
    int TrackMode = 0;                 // which runs are kept: 0 every run, 1 finished runs only, 2 PB only
    UPROPERTY()
    int HistoryKeep = 3000;            // newest lines kept in VhRouteHistoryV4 (1000..3000)
    UPROPERTY()
    int FeedMode = 0;                  // corner view (kept between levels): 0 minimap, 1 chase cam, 2 chase cam no clip, 3 off
    UPROPERTY()
    float64 MiniZoom = 1.0;
    UPROPERTY()
    float64 FeedBase = 650.0;
    UPROPERTY()
    float64 FeedSpin = 12.0;
    UPROPERTY()
    int KeyMenu = 3;                   // key pool index (F3..F10 = 0..7, A..Z = 8..33, 0..9 = 34..43, then Insert Home PageUp PageDown Period Hyphen)
    UPROPERTY()
    int KeyTrial = 4;
    UPROPERTY()
    int KeyCorner = 4;                 // used with Shift
    UPROPERTY()
    int KeyShow = 2;                   // used with Shift
    UPROPERTY()
    int KeyGate1 = 29;
    UPROPERTY()
    int KeyGate2 = 9;
}

// v1|ATTEMPT|Map|Route|Outcome|IL_ms|Splits_ms(;)|Gates|Utc  - export log
UCLASS()
class UVhRouteHistory : USaveGame
{
    UPROPERTY()
    TArray<FString> Entries;
}

// Attempt spool (run store feed): the history slot above is capped at 3000 lines, this ring keeps 256 x 255 = 65280 attempts.
// VhSpoolHead says which chunk is open; VhSpool_<chunk % 256> holds "H|1|<chunk>" then up to 255 lines. Export only: never read
// back by the game, never loaded when a menu opens, written once per attempt end.
UCLASS()
class UVhSpoolHead : USaveGame
{
    UPROPERTY()
    int Version = 1;
    UPROPERTY()
    int Chunk = 0;
}

UCLASS()
class UVhSpoolChunk : USaveGame
{
    UPROPERTY()
    TArray<FString> Entries;
}

// ---- gate marker ----------------------------------------------------------------------

UCLASS()
class AVhGateMarker : AActor
{
    UPROPERTY(DefaultComponent, RootComponent)
    USceneComponent MarkerRoot;
    UPROPERTY(DefaultComponent, Attach = MarkerRoot)
    UStaticMeshComponent Pole;
    UPROPERTY(DefaultComponent, Attach = MarkerRoot)
    UStaticMeshComponent Ball;
    UPROPERTY(DefaultComponent, Attach = MarkerRoot)
    UTextRenderComponent Number;

    UMaterialInstanceDynamic PoleMat;
    UMaterialInstanceDynamic BallMat;

    void Setup(UStaticMesh Cylinder, UStaticMesh Sphere, UMaterialInterface Mat, int Index, bool bShowNumber, float32 GateRadius)
    {
        SetActorEnableCollision(false);
        // Big enough to spot from a distance: 4 m pole centred on the checkpoint, 60 cm ball on top.
        Part(Pole, Cylinder, FVector(0, 0, 0), FVector(0.15, 0.15, 4.0));
        Part(Ball, Sphere, FVector(0, 0, 230), FVector(0.6, 0.6, 0.6));
        if (Mat != nullptr)
        {
            PoleMat = Pole.CreateDynamicMaterialInstance(0, Mat);
            BallMat = Ball.CreateDynamicMaterialInstance(0, Mat);
        }
        Number.SetCollisionEnabled(ECollisionEnabled::NoCollision);
        Number.SetRelativeLocation(FVector(0, 0, 290));
        Number.SetHorizontalAlignment(EHorizTextAligment::EHTA_Center);
        Number.SetWorldSize(110.0);
        FString NumStr = f"{Index}";
        Number.SetText(FText::FromString(NumStr));
        Number.SetHiddenInGame(!bShowNumber);
    }

    void Part(UStaticMeshComponent Comp, UStaticMesh Mesh, FVector Loc, FVector Scale)
    {
        Comp.SetMobility(EComponentMobility::Movable);
        Comp.SetStaticMesh(Mesh);
        Comp.SetCollisionEnabled(ECollisionEnabled::NoCollision);
        Comp.SetCastShadow(false);
        Comp.SetRelativeLocation(Loc);
        Comp.SetRelativeScale3D(Scale);
    }

    void SetColour(FLinearColor C)
    {
        if (PoleMat != nullptr)
            PoleMat.SetVectorParameterValue(n"Color", C);
        if (BallMat != nullptr)
            BallMat.SetVectorParameterValue(n"Color", C);
        Number.SetTextRenderColor(FColor(uint8(C.R * 255), uint8(C.G * 255), uint8(C.B * 255), 255));
    }

    void FaceCamera(FVector Cam)
    {
        FVector D = Cam - GetActorLocation();
        float64 Yaw = Math::RadiansToDegrees(Math::Atan2(D.Y, D.X));
        Number.SetWorldRotation(FRotator(0, Yaw, 0));
    }
}

// One small dot of a checkpoint's radius ring (a ring of these marks the trigger sphere's edge at gate height).
const int VHR_RING_DOTS = 28;

UCLASS()
class AVhRadiusDot : AActor
{
    UPROPERTY(DefaultComponent, RootComponent)
    USceneComponent DotRoot;
    UPROPERTY(DefaultComponent, Attach = DotRoot)
    UStaticMeshComponent Dot;
    UMaterialInstanceDynamic DotMat;

    void Setup(UStaticMesh Sphere, UMaterialInterface Mat)
    {
        SetActorEnableCollision(false);
        Dot.SetMobility(EComponentMobility::Movable);
        Dot.SetStaticMesh(Sphere);
        Dot.SetCollisionEnabled(ECollisionEnabled::NoCollision);
        Dot.SetCastShadow(false);
        Dot.SetRelativeScale3D(FVector(0.2, 0.2, 0.2));
        if (Mat != nullptr)
            DotMat = Dot.CreateDynamicMaterialInstance(0, Mat);
    }

    void SetColour(FLinearColor C)
    {
        if (DotMat != nullptr)
            DotMat.SetVectorParameterValue(n"Color", C);
    }
}

// ---- menu widget (built in code) --------------------------------------------------------

UCLASS()
class UVhRouteMenu : UUserWidget
{
    UCanvasPanel Root;
    UCanvasPanel Panel;
    UCanvasPanel MapArea;
    UImage AccentBar;
    UTextBlock Title;
    UTextBlock Subtitle;
    UTextBlock KeyA;               // small colour key, top right, the same place on every page
    UTextBlock KeyB;
    TArray<UTextBlock> KeyTx;       // key items: a colour swatch (a bar) and a short label
    TArray<UCanvasPanelSlot> KeyTxSlots;
    int KeyN = 0;
    TArray<UTextBlock> Tabs;
    TArray<UTextBlock> Left;
    TArray<UTextBlock> Right;
    UTextBlock Footer;
    UTextBlock Footer2;
    TArray<UImage> Dots;
    TArray<UTextBlock> Labels;
    int DotsUsed = 0;
    int LabelsUsed = 0;
    FSlateFontInfo BaseFont;
    bool bBuilt = false;
    URoutebookSubsystem Owner;           // set for the main menu only (the minimap leaves it empty)
    TArray<UImage> BtnBg;
    TArray<UTextBlock> Btns;
    UImage CloseBg;
    UTextBlock CloseBtn;
    TArray<UTextBlock> Mid;               // "Everything" layout: middle and right columns
    TArray<UTextBlock> Col3;
    UImage Sep0;
    UImage Sep1;
    UImage Sep2;
    UCanvasPanelSlot MapSlot;
    UCanvasPanelSlot MapBgSlot;
    // Look (Classic / Chill / Matrix / Neon / Chaos): background, animated accent, Matrix rain.
    UImage Bg;
    TArray<UImage> Edges;
    TArray<UTextBlock> Rain;
    TArray<UCanvasPanelSlot> RainSlot;
    TArray<float64> RainY;
    TArray<float64> RainSpeed;
    TArray<FString> Glyphs;
    UCanvasPanelSlot TitleSlot;
    int Look = 0;
    int AppliedLook = -1;
    float64 LookT = 0;
    float64 RainClock = 0;
    FLinearColor CurAccent = FLinearColor(1, 0.72, 0.15, 1);

    // Widget Tick keeps running while the game is paused, so the open menu reads keys and mouse here.
    UFUNCTION(BlueprintOverride)
    void Tick(FGeometry MyGeometry, float InDeltaTime)
    {
        if (Owner != nullptr)
        {
            Owner.MenuTick();
            LookTick(InDeltaTime);
        }
    }

    FLinearColor Tint(FLinearColor C)
    {
        float64 Lum = C.R * 0.3 + C.G * 0.59 + C.B * 0.11;
        bool bGrey = Math::Abs(C.R - C.G) < 0.12 && Math::Abs(C.G - C.B) < 0.12;
        if (Look == 1)
            return FLinearColor(C.R * 0.88 + 0.02, C.G * 0.94 + 0.03, C.B + 0.06, C.A);
        if (Look == 2)
        {
            if (C.R > C.G + 0.3)
                return C;
            return FLinearColor(Lum * 0.35, Lum * 1.05, Lum * 0.4, C.A);
        }
        if (Look == 3 && bGrey)
            return FLinearColor(Lum * 0.95 + 0.04, Lum * 0.8 + 0.02, Lum + 0.06, C.A);
        return C;
    }

    FString RainColumn()
    {
        FString S = "";
        for (int k = 0; k < 11; k++)
        {
            S += Glyphs[Math::RandRange(0, Glyphs.Num() - 1)];
            if (k < 10)
                S += "\n";
        }
        return S;
    }

    void ApplyLook(int NewLook)
    {
        if (!bBuilt || NewLook == AppliedLook)
            return;
        AppliedLook = NewLook;
        Look = NewLook;
        FLinearColor BgC = FLinearColor(0.025, 0.027, 0.034, 0.93);
        if (Look == 1) BgC = FLinearColor(0.07, 0.1, 0.15, 0.88);
        if (Look == 2) BgC = FLinearColor(0.0, 0.03, 0.012, 0.92);
        if (Look == 3) BgC = FLinearColor(0.045, 0.02, 0.09, 0.93);
        if (Look == 4) BgC = FLinearColor(0.07, 0.0, 0.12, 0.93);
        Bg.SetColorAndOpacity(BgC);
        ESlateVisibility EdgeV = Look == 0 ? ESlateVisibility::Collapsed : ESlateVisibility::HitTestInvisible;
        for (int i = 0; i < Edges.Num(); i++)
            Edges[i].SetVisibility(EdgeV);
        ESlateVisibility RainV = Look == 2 ? ESlateVisibility::HitTestInvisible : ESlateVisibility::Collapsed;
        for (int i = 0; i < Rain.Num(); i++)
            Rain[i].SetVisibility(RainV);
        if (Look == 0)
            AccentBar.SetColorAndOpacity(CurAccent);
        if (TitleSlot != nullptr)
            TitleSlot.SetPosition(FVector2D(28, 18));
    }

    void LookTick(float Dt)
    {
        if (Look == 0 || !bBuilt)
            return;
        LookT += Dt;
        FLinearColor C = FLinearColor(0.56, 0.78, 1.0, 1);
        if (Look == 2)
            C = FLinearColor(0.3, 1.0, 0.4, 1);
        if (Look == 3)
        {
            float64 K = (Math::Sin(LookT * 1.4) + 1.0) * 0.5;
            C = FLinearColor(1.0 - 0.81 * K, 0.23 + 0.77 * K, 0.83 + 0.11 * K, 1);
        }
        if (Look == 4)
            C = FLinearColor(0.6 + 0.4 * Math::Sin(LookT * 3.0), 0.6 + 0.4 * Math::Sin(LookT * 3.0 + 2.1), 0.6 + 0.4 * Math::Sin(LookT * 3.0 + 4.2), 1);
        AccentBar.SetColorAndOpacity(C);
        for (int i = 0; i < Edges.Num(); i++)
            Edges[i].SetColorAndOpacity(FLinearColor(C.R, C.G, C.B, 0.6));
        if (Look == 4)
        {
            Title.SetColorAndOpacity(FSlateColor(C));
            if (TitleSlot != nullptr)
                TitleSlot.SetPosition(FVector2D(28 + Math::Sin(LookT * 3.0) * 6.0, 18 + Math::Sin(LookT * 4.4) * 3.0));
        }
        if (Look == 2)
        {
            RainClock += Dt;
            bool bNew = RainClock > 0.12;
            if (bNew)
                RainClock = 0;
            for (int i = 0; i < Rain.Num(); i++)
            {
                RainY[i] += RainSpeed[i] * Dt;
                if (RainY[i] > VHR_MENU_H)
                    RainY[i] = -190;
                if (RainSlot[i] != nullptr)
                    RainSlot[i].SetPosition(FVector2D(18 + i * 46, RainY[i]));
                if (bNew)
                    Rain[i].SetText(FText::FromString(RainColumn()));
            }
        }
    }

    void Build()
    {
        if (bBuilt)
            return;
        Root = Cast<UCanvasPanel>(ConstructWidget(TSubclassOf<UWidget>(UCanvasPanel::StaticClass())));
        if (Root == nullptr)
            return;
        SetRootWidget(Root);
        BaseFont = FindGameFont();

        Panel = Cast<UCanvasPanel>(ConstructWidget(TSubclassOf<UWidget>(UCanvasPanel::StaticClass())));
        UCanvasPanelSlot PS = Root.AddChildToCanvas(Panel);
        FAnchors Mid0;
        Mid0.Minimum = FVector2D(0.5, 0.5);
        Mid0.Maximum = FVector2D(0.5, 0.5);
        PS.SetAnchors(Mid0);
        PS.SetAlignment(FVector2D(0.5, 0.5));
        PS.SetPosition(FVector2D(0, 0));
        PS.SetSize(FVector2D(VHR_MENU_W, VHR_MENU_H));

        Bg = AddRect(Panel, FLinearColor(0.025, 0.027, 0.034, 0.93), 0, 0, VHR_MENU_W, VHR_MENU_H);
        FString GlyphList = "0123456789ABCDEFGHJKLMNPQRSTUVWXYZ";
        Glyphs.Add("0");
        Glyphs.Add("1");
        Glyphs.Add("2");
        Glyphs.Add("3");
        Glyphs.Add("4");
        Glyphs.Add("5");
        Glyphs.Add("6");
        Glyphs.Add("7");
        Glyphs.Add("8");
        Glyphs.Add("9");
        Glyphs.Add("A");
        Glyphs.Add("B");
        Glyphs.Add("C");
        Glyphs.Add("D");
        Glyphs.Add("E");
        Glyphs.Add("F");
        Glyphs.Add("G");
        Glyphs.Add("H");
        Glyphs.Add("J");
        Glyphs.Add("K");
        Glyphs.Add("L");
        Glyphs.Add("M");
        Glyphs.Add("N");
        Glyphs.Add("P");
        Glyphs.Add("Q");
        Glyphs.Add("R");
        Glyphs.Add("S");
        Glyphs.Add("T");
        Glyphs.Add("U");
        Glyphs.Add("V");
        Glyphs.Add("W");
        Glyphs.Add("X");
        Glyphs.Add("Y");
        Glyphs.Add("Z");
        for (int i = 0; i < 36; i++)
        {
            UTextBlock R = AddText(Panel, "", 12, FLinearColor(0.1, 1.0, 0.3, 0.22), 18 + i * 46, -190);
            R.SetVisibility(ESlateVisibility::Collapsed);
            Rain.Add(R);
            RainSlot.Add(Cast<UCanvasPanelSlot>(R.Slot));
            RainY.Add(((i * 37) % 100) * 9.0 - 190.0);
            RainSpeed.Add(70.0 + ((i * 53) % 90));
        }
        AccentBar = AddRect(Panel, FLinearColor(1, 0.72, 0.15, 1), 0, 0, VHR_MENU_W, 4);
        Edges.Add(AddRect(Panel, FLinearColor(1, 1, 1, 0.6), 0, 0, 3, VHR_MENU_H));
        Edges.Add(AddRect(Panel, FLinearColor(1, 1, 1, 0.6), VHR_MENU_W - 3, 0, 3, VHR_MENU_H));
        Edges.Add(AddRect(Panel, FLinearColor(1, 1, 1, 0.6), 0, VHR_MENU_H - 3, VHR_MENU_W, 3));
        for (int i = 0; i < Edges.Num(); i++)
            Edges[i].SetVisibility(ESlateVisibility::Collapsed);
        Panel.SetClipping(EWidgetClipping::ClipToBounds);
        AddRect(Panel, FLinearColor(1, 1, 1, 0.07), 28, 118, VHR_MENU_W - 56, 1);
        Sep0 = AddRect(Panel, FLinearColor(1, 1, 1, 0.07), VHR_RIGHT_X - 24, 132, 1, VHR_MENU_H - 230);
        Sep1 = AddRect(Panel, FLinearColor(1, 1, 1, 0.07), 335, 132, 1, VHR_MENU_H - 230);
        Sep2 = AddRect(Panel, FLinearColor(1, 1, 1, 0.07), 1065, 132, 1, VHR_MENU_H - 230);
        Sep1.SetVisibility(ESlateVisibility::Collapsed);
        Sep2.SetVisibility(ESlateVisibility::Collapsed);
        Title = AddText(Panel, "", 22, VhrWhite(), 28, 18);
        TitleSlot = Cast<UCanvasPanelSlot>(Title.Slot);
        Subtitle = AddText(Panel, "", 11, VhrGrey(), 30, 54);
        KeyA = AddText(Panel, "", 11, VhrGrey(), 1040, 54);
        KeyB = AddText(Panel, "", 11, VhrGrey(), 1040, 84);
        for (int i = 0; i < 16; i++)
        {
            UTextBlock KT = AddText(Panel, "", 11, VhrGrey(), 0, 0);
            KeyTx.Add(KT);
            KeyTxSlots.Add(Cast<UCanvasPanelSlot>(KT.Slot));
        }
        for (int i = 0; i < VhrTab::Count; i++)
            Tabs.Add(AddText(Panel, "", 14, VhrGrey(), 30 + i * 230, 82));

        MapArea = Cast<UCanvasPanel>(ConstructWidget(TSubclassOf<UWidget>(UCanvasPanel::StaticClass())));
        UCanvasPanelSlot MS = Panel.AddChildToCanvas(MapArea);
        MS.SetPosition(FVector2D(28, 132));
        MS.SetSize(FVector2D(920, 640));
        MapSlot = MS;
        UImage MapBgImg = AddRect(MapArea, FLinearColor(1, 1, 1, 0.03), 0, 0, 920, 640);
        MapBgSlot = Cast<UCanvasPanelSlot>(MapBgImg.Slot);

        for (int i = 0; i < VHR_ROWS; i++)
        {
            Left.Add(AddText(Panel, "", VHR_TEXT, VhrWhite(), 30, VHR_ROW_Y + i * VHR_ROW_H));
            Right.Add(AddText(Panel, "", VHR_TEXT, VhrWhite(), VHR_RIGHT_X, VHR_ROW_Y + i * VHR_ROW_H));
            Mid.Add(AddText(Panel, "", VHR_TEXT, VhrWhite(), 350, VHR_ROW_Y + i * VHR_ROW_H));
            Col3.Add(AddText(Panel, "", VHR_TEXT, VhrWhite(), 1080, VHR_ROW_Y + i * VHR_ROW_H));
        }
        for (int i = 0; i < 64; i++)
        {
            UImage Bar = AddRect(Panel, FLinearColor(1, 1, 1, 0.5), 0, 0, 10, 10);
            Bar.SetVisibility(ESlateVisibility::Collapsed);
            Bars.Add(Bar);
            BarSlots.Add(Cast<UCanvasPanelSlot>(Bar.Slot));
        }
        AddRect(Panel, FLinearColor(1, 1, 1, 0.07), 28, VHR_MENU_H - 84, VHR_MENU_W - 56, 1);
        Footer = AddText(Panel, "", 11, VhrGrey(), 30, VHR_MENU_H - 70);
        Footer2 = AddText(Panel, "", 11, VhrGrey(), 30, VHR_MENU_H - 44);
        for (int i = 0; i < VHR_BTN_N; i++)
        {
            BtnBg.Add(AddRect(Panel, FLinearColor(1, 1, 1, 0.08), 28 + i * VHR_BTN_GAP, VHR_BTN_Y, VHR_BTN_W, VHR_BTN_H));
            Btns.Add(AddText(Panel, "", 12, VhrWhite(), 40 + i * VHR_BTN_GAP, VHR_BTN_Y + 8));
        }
        CloseBg = AddRect(Panel, FLinearColor(1, 1, 1, 0.08), VHR_MENU_W - 170, 16, 142, 34);
        CloseBtn = AddText(Panel, "CLOSE  (F6)", 12, VhrWhite(), VHR_MENU_W - 158, 24);
        bBuilt = true;
    }

    FSlateFontInfo FindGameFont()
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
                UTextBlock Text = Cast<UTextBlock>(Inner[j]);
                if (Text != nullptr)
                    return Text.Font;
            }
        }
        UTextBlock Fallback = Cast<UTextBlock>(ConstructWidget(TSubclassOf<UWidget>(UTextBlock::StaticClass())));
        return Fallback.Font;
    }

    UImage AddRect(UCanvasPanel Into, FLinearColor Color, float X, float Y, float SX, float SY)
    {
        UImage Img = Cast<UImage>(ConstructWidget(TSubclassOf<UWidget>(UImage::StaticClass())));
        Img.SetColorAndOpacity(Color);
        UCanvasPanelSlot S = Into.AddChildToCanvas(Img);
        S.SetPosition(FVector2D(X, Y));
        S.SetSize(FVector2D(SX, SY));
        return Img;
    }

    UTextBlock AddText(UCanvasPanel Into, FString Value, int Size, FLinearColor Color, float X, float Y)
    {
        UTextBlock Text = Cast<UTextBlock>(ConstructWidget(TSubclassOf<UWidget>(UTextBlock::StaticClass())));
        FSlateFontInfo Font = BaseFont;
        Font.Size = Size;
        Text.SetFont(Font);
        Text.SetColorAndOpacity(FSlateColor(Color));
        Text.SetShadowOffset(FVector2D(1, 1));
        Text.SetShadowColorAndOpacity(FLinearColor(0, 0, 0, 0.7));
        Text.SetText(FText::FromString(Value));
        UCanvasPanelSlot S = Into.AddChildToCanvas(Text);
        S.SetPosition(FVector2D(X, Y));
        S.SetAutoSize(true);
        return Text;
    }

    void SetLine(UTextBlock T, FString Value, FLinearColor C)
    {
        T.SetText(FText::FromString(Value));
        T.SetColorAndOpacity(FSlateColor(Tint(C)));
    }

    // Coloured bars drawn over the rows (gap to PB, section gains and losses). A pool: UseBar takes the next free one.
    TArray<UImage> Bars;
    TArray<UCanvasPanelSlot> BarSlots;
    int BarN = 0;

    void UseBar(float64 X, float64 Y, float64 W, float64 H, FLinearColor C)
    {
        if (BarN >= Bars.Num())
            return;
        UCanvasPanelSlot S = BarSlots[BarN];
        UImage B = Bars[BarN];
        BarN++;
        if (S == nullptr)
            return;
        S.SetPosition(FVector2D(X, Y));
        S.SetSize(FVector2D(W, H));
        B.SetColorAndOpacity(C);
        B.SetVisibility(ESlateVisibility::HitTestInvisible);
    }

    void KeyClear()
    {
        for (int i = 0; i < KeyTx.Num(); i++)
            SetLine(KeyTx[i], "", VhrGrey());
        KeyN = 0;
        SetLine(KeyA, "", VhrGrey());
        SetLine(KeyB, "", VhrGrey());
    }

    void KeyItem(float64 X, float64 Y, FString Label, FLinearColor Sw, bool bSw)
    {
        float64 TX = X;
        if (bSw)
        {
            UseBar(X, Y + 2, 12, 12, Sw);
            TX = X + 18;
        }
        if (KeyN >= KeyTx.Num())
            return;
        SetLine(KeyTx[KeyN], Label, VhrGrey());
        KeyTxSlots[KeyN].SetPosition(FVector2D(TX, Y));
        KeyN++;
    }

    void ClearRows()
    {
        for (int i = 0; i < Bars.Num(); i++)
            Bars[i].SetVisibility(ESlateVisibility::Collapsed);
        BarN = 0;
        SetLine(Footer, "", VhrGrey());
        SetLine(Footer2, "", VhrGrey());
        for (int i = 0; i < VHR_ROWS; i++)
        {
            SetLine(Left[i], "", VhrWhite());
            SetLine(Right[i], "", VhrWhite());
            SetLine(Mid[i], "", VhrWhite());
            SetLine(Col3[i], "", VhrWhite());
        }
    }

    // Show the given labels on the bottom buttons; unused buttons are hidden.
    void SetButtons(TArray<FString> Labels)
    {
        for (int i = 0; i < Btns.Num(); i++)
        {
            bool bOn = i < Labels.Num() && Labels[i].Len() > 0;
            ESlateVisibility V = bOn ? ESlateVisibility::HitTestInvisible : ESlateVisibility::Collapsed;
            Btns[i].SetVisibility(V);
            BtnBg[i].SetVisibility(V);
            if (bOn)
                Btns[i].SetText(FText::FromString(Labels[i]));
        }
    }

    void HoverButtons(int Hover, bool bClose)
    {
        for (int i = 0; i < BtnBg.Num(); i++)
            BtnBg[i].SetColorAndOpacity(FLinearColor(1, 1, 1, i == Hover ? 0.22 : 0.08));
        if (CloseBg != nullptr)
            CloseBg.SetColorAndOpacity(FLinearColor(1, 1, 1, bClose ? 0.22 : 0.08));
    }

    void SetAccent(FLinearColor C)
    {
        CurAccent = C;
        if (Look == 0)
            AccentBar.SetColorAndOpacity(C);
    }

    void PlaceMap(float64 X, float64 Y, float64 W, float64 H)
    {
        MapSlot.SetPosition(FVector2D(X, Y));
        MapSlot.SetSize(FVector2D(W, H));
        MapBgSlot.SetSize(FVector2D(W, H));
        MapArea.SetClipping(EWidgetClipping::ClipToBounds);
    }

    void SetAllLayout(bool bAll)
    {
        ESlateVisibility On = ESlateVisibility::HitTestInvisible;
        ESlateVisibility Off = ESlateVisibility::Collapsed;
        Sep0.SetVisibility(bAll ? Off : On);
        Sep1.SetVisibility(bAll ? On : Off);
        Sep2.SetVisibility(bAll ? On : Off);
    }

    void ShowMap(bool bShow)
    {
        MapArea.SetVisibility(bShow ? ESlateVisibility::HitTestInvisible : ESlateVisibility::Collapsed);
    }

    // ---- map drawing pools ----

    void BeginMap()
    {
        DotsUsed = 0;
        LabelsUsed = 0;
    }

    void Dot(float X, float Y, float Size, FLinearColor C, bool bRound)
    {
        UImage Img;
        if (DotsUsed < Dots.Num())
            Img = Dots[DotsUsed];
        else
        {
            Img = Cast<UImage>(ConstructWidget(TSubclassOf<UWidget>(UImage::StaticClass())));
            MapArea.AddChildToCanvas(Img);
            Dots.Add(Img);
        }
        DotsUsed++;
        FSlateBrush Brush;
        Brush.DrawAs = bRound ? ESlateBrushDrawType::RoundedBox : ESlateBrushDrawType::Box;
        Brush.TintColor = FSlateColor(FLinearColor(1, 1, 1, 1));
        if (bRound)
            Brush.OutlineSettings.RoundingType = ESlateBrushRoundingType::HalfHeightRadius;
        Img.SetBrush(Brush);
        Img.SetColorAndOpacity(C);
        UCanvasPanelSlot S = Cast<UCanvasPanelSlot>(Img.Slot);
        S.SetPosition(FVector2D(X - Size * 0.5, Y - Size * 0.5));
        S.SetSize(FVector2D(Size, Size));
        Img.SetVisibility(ESlateVisibility::HitTestInvisible);
    }

    // A faint outline circle (checkpoint radius).
    void Ring(float X, float Y, float Diameter, FLinearColor C)
    {
        UImage Img;
        if (DotsUsed < Dots.Num())
            Img = Dots[DotsUsed];
        else
        {
            Img = Cast<UImage>(ConstructWidget(TSubclassOf<UWidget>(UImage::StaticClass())));
            MapArea.AddChildToCanvas(Img);
            Dots.Add(Img);
        }
        DotsUsed++;
        FSlateBrush Brush;
        Brush.DrawAs = ESlateBrushDrawType::RoundedBox;
        Brush.TintColor = FSlateColor(FLinearColor(1, 1, 1, 0.07));
        Brush.OutlineSettings.RoundingType = ESlateBrushRoundingType::HalfHeightRadius;
        Brush.OutlineSettings.Width = float32(1.5);
        Brush.OutlineSettings.Color = FSlateColor(FLinearColor(1, 1, 1, 1));
        Img.SetBrush(Brush);
        Img.SetColorAndOpacity(C);
        UCanvasPanelSlot S = Cast<UCanvasPanelSlot>(Img.Slot);
        S.SetPosition(FVector2D(X - Diameter * 0.5, Y - Diameter * 0.5));
        S.SetSize(FVector2D(Diameter, Diameter));
        Img.SetVisibility(ESlateVisibility::HitTestInvisible);
    }

    void Label(float X, float Y, FString Value, int Size, FLinearColor C)
    {
        UTextBlock T;
        if (LabelsUsed < Labels.Num())
            T = Labels[LabelsUsed];
        else
        {
            T = AddText(MapArea, "", Size, C, 0, 0);
            Labels.Add(T);
        }
        LabelsUsed++;
        FSlateFontInfo Font = BaseFont;
        Font.Size = Size;
        T.SetFont(Font);
        SetLine(T, Value, C);
        UCanvasPanelSlot S = Cast<UCanvasPanelSlot>(T.Slot);
        S.SetPosition(FVector2D(X, Y));
        T.SetVisibility(ESlateVisibility::HitTestInvisible);
    }

    void EndMap()
    {
        for (int i = DotsUsed; i < Dots.Num(); i++)
            Dots[i].SetVisibility(ESlateVisibility::Collapsed);
        for (int i = LabelsUsed; i < Labels.Num(); i++)
            Labels[i].SetVisibility(ESlateVisibility::Collapsed);
    }
}

// ---- minimap (top-left, always on top, follows the player) ----------------------------------------

const float32 VHR_MINI = 360;

UCLASS()
class UVhMiniMap : UVhRouteMenu
{
    void BuildMini()
    {
        if (bBuilt)
            return;
        Root = Cast<UCanvasPanel>(ConstructWidget(TSubclassOf<UWidget>(UCanvasPanel::StaticClass())));
        if (Root == nullptr)
            return;
        SetRootWidget(Root);
        BaseFont = FindGameFont();
        Panel = Cast<UCanvasPanel>(ConstructWidget(TSubclassOf<UWidget>(UCanvasPanel::StaticClass())));
        UCanvasPanelSlot PS = Root.AddChildToCanvas(Panel);
        FAnchors Corner;
        Corner.Minimum = FVector2D(0.0, 0.0);
        Corner.Maximum = FVector2D(0.0, 0.0);
        PS.SetAnchors(Corner);
        PS.SetAlignment(FVector2D(0.0, 0.0));
        PS.SetPosition(FVector2D(32, 32));
        PS.SetSize(FVector2D(VHR_MINI, VHR_MINI));
        AddRect(Panel, FLinearColor(0.02, 0.022, 0.03, 0.62), 0, 0, VHR_MINI, VHR_MINI);
        MapArea = Cast<UCanvasPanel>(ConstructWidget(TSubclassOf<UWidget>(UCanvasPanel::StaticClass())));
        UCanvasPanelSlot MS = Panel.AddChildToCanvas(MapArea);
        MS.SetPosition(FVector2D(0, 0));
        MS.SetSize(FVector2D(VHR_MINI, VHR_MINI));
        MapArea.SetClipping(EWidgetClipping::ClipToBounds);
        AccentBar = AddRect(Panel, FLinearColor(1, 0.72, 0.15, 1), 0, 0, VHR_MINI, 3);
        bBuilt = true;
    }
}

// ---- ghost showcase window (F5; temporary, for showing off ghosts and split screen) ----------------

const float32 VHS_W = 720;
const float32 VHS_H = 640;
const int VHS_ROWS = 16;

UCLASS()
class UVhShowcase : UVhRouteMenu
{
    TArray<UTextBlock> SRows;
    TArray<UImage> SBtnBg;
    TArray<UTextBlock> SBtn;
    UTextBlock STitle;
    UTextBlock SSub;
    UTextBlock SFoot;
    UImage SHover;

    void BuildShowcase()
    {
        Root = Cast<UCanvasPanel>(ConstructWidget(TSubclassOf<UWidget>(UCanvasPanel::StaticClass())));
        SetRootWidget(Root);
        BaseFont = FindGameFont();
        Panel = Cast<UCanvasPanel>(ConstructWidget(TSubclassOf<UWidget>(UCanvasPanel::StaticClass())));
        UCanvasPanelSlot PS = Root.AddChildToCanvas(Panel);
        FAnchors Mid;
        Mid.Minimum = FVector2D(0.5, 0.5);
        Mid.Maximum = FVector2D(0.5, 0.5);
        PS.SetAnchors(Mid);
        PS.SetAlignment(FVector2D(0.5, 0.5));
        PS.SetPosition(FVector2D(0, 0));
        PS.SetSize(FVector2D(VHS_W, VHS_H));
        AddRect(Panel, FLinearColor(0.03, 0.035, 0.045, 0.93), 0, 0, VHS_W, VHS_H);
        AddRect(Panel, FLinearColor(0.56, 0.85, 1.0, 1), 0, 0, VHS_W, 4);
        STitle = AddText(Panel, "GHOST SHOWCASE", 22, VhrWhite(), 24, 16);
        SSub = AddText(Panel, "", 11, VhrGrey(), 26, 52);
        SHover = AddRect(Panel, FLinearColor(1, 1, 1, 0.06), 16, 0, VHS_W - 32, 24);
        for (int i = 0; i < VHS_ROWS; i++)
            SRows.Add(AddText(Panel, "", 14, VhrWhite(), 26, 86 + i * 26));
        for (int b = 0; b < 4; b++)
        {
            SBtnBg.Add(AddRect(Panel, FLinearColor(1, 1, 1, 0.08), 20 + b * 172, 520, 160, 40));
            SBtn.Add(AddText(Panel, "", 13, VhrWhite(), 32 + b * 172, 530));
        }
        SFoot = AddText(Panel, "", 11, VhrGrey(), 26, 586);
        SetVisibility(ESlateVisibility::HitTestInvisible);
    }
}

// ---- tracker ------------------------------------------------------------------------------

// Watching two ghosts: a second camera that follows the other ghost and draws into the right half of the screen.
UCLASS()
class AVhSplitCam : AActor
{
    UPROPERTY(DefaultComponent, RootComponent)
    USceneCaptureComponent2D Cap;
}

// Live feed: a chase camera's picture shown where the minimap normally sits (Shift+F7).
UCLASS()
class UVhLiveFeed : UUserWidget
{
    UTextBlock Tag;

    void Build(UTextureRenderTarget2D RT)
    {
        UCanvasPanel Root = Cast<UCanvasPanel>(ConstructWidget(TSubclassOf<UWidget>(UCanvasPanel::StaticClass())));
        SetRootWidget(Root);
        UImage Pic = Cast<UImage>(ConstructWidget(TSubclassOf<UWidget>(UImage::StaticClass())));
        Pic.SetBrushResourceObject(RT);
        UCanvasPanelSlot S = Root.AddChildToCanvas(Pic);
        S.SetPosition(FVector2D(32, 32));
        S.SetSize(FVector2D(VHR_MINI, VHR_MINI));
        Tag = Cast<UTextBlock>(ConstructWidget(TSubclassOf<UWidget>(UTextBlock::StaticClass())));
        FSlateFontInfo F = Tag.Font;
        F.Size = 11;
        Tag.SetFont(F);
        Tag.SetShadowOffset(FVector2D(1, 1));
        Tag.SetShadowColorAndOpacity(FLinearColor(0, 0, 0, 0.9));
        UCanvasPanelSlot TS = Root.AddChildToCanvas(Tag);
        TS.SetPosition(FVector2D(40, 36));
        TS.SetAutoSize(true);
        SetVisibility(ESlateVisibility::HitTestInvisible);
    }
}

// Two halves side by side, each with its own camera picture and a label (run number and time).
UCLASS()
class UVhSplitView : UUserWidget
{
    UTextBlock LabelL;
    UTextBlock LabelR;

    void AddHalf(UCanvasPanel Root, UTextureRenderTarget2D RT, float X0, float X1)
    {
        UImage Pic = Cast<UImage>(ConstructWidget(TSubclassOf<UWidget>(UImage::StaticClass())));
        Pic.SetBrushResourceObject(RT);
        UCanvasPanelSlot S = Root.AddChildToCanvas(Pic);
        FAnchors A;
        A.Minimum = FVector2D(X0, 0);
        A.Maximum = FVector2D(X1, 1);
        S.SetAnchors(A);
        S.SetOffsets(FMargin(0, 0, 0, 0));
    }

    UTextBlock AddLabel(UCanvasPanel Root, float X)
    {
        UTextBlock T = Cast<UTextBlock>(ConstructWidget(TSubclassOf<UWidget>(UTextBlock::StaticClass())));
        FSlateFontInfo F = T.Font;
        F.Size = 22;
        T.SetFont(F);
        T.SetShadowOffset(FVector2D(2, 2));
        T.SetShadowColorAndOpacity(FLinearColor(0, 0, 0, 0.9));
        UCanvasPanelSlot S = Root.AddChildToCanvas(T);
        FAnchors A;
        A.Minimum = FVector2D(X, 0);
        A.Maximum = FVector2D(X, 0);
        S.SetAnchors(A);
        S.SetPosition(FVector2D(24, 250));
        S.SetAutoSize(true);
        return T;
    }

    void Build(UTextureRenderTarget2D RTL, UTextureRenderTarget2D RTR)
    {
        UCanvasPanel Root = Cast<UCanvasPanel>(ConstructWidget(TSubclassOf<UWidget>(UCanvasPanel::StaticClass())));
        SetRootWidget(Root);
        // Solid backdrop: the game's own ghost view underneath must never show through the pictures.
        UImage Back = Cast<UImage>(ConstructWidget(TSubclassOf<UWidget>(UImage::StaticClass())));
        Back.SetColorAndOpacity(FLinearColor(0, 0, 0, 1));
        UCanvasPanelSlot BS = Root.AddChildToCanvas(Back);
        FAnchors Full;
        Full.Minimum = FVector2D(0, 0);
        Full.Maximum = FVector2D(1, 1);
        BS.SetAnchors(Full);
        BS.SetOffsets(FMargin(0, 0, 0, 0));
        AddHalf(Root, RTL, 0, 0.5);
        AddHalf(Root, RTR, 0.5, 1);
        UImage Line = Cast<UImage>(ConstructWidget(TSubclassOf<UWidget>(UImage::StaticClass())));
        Line.SetColorAndOpacity(FLinearColor(0, 0, 0, 1));
        UCanvasPanelSlot L = Root.AddChildToCanvas(Line);
        FAnchors Mid;
        Mid.Minimum = FVector2D(0.5, 0);
        Mid.Maximum = FVector2D(0.5, 1);
        L.SetAnchors(Mid);
        L.SetOffsets(FMargin(-3, 0, 6, 0));
        LabelL = AddLabel(Root, 0);
        LabelR = AddLabel(Root, 0.5);
        SetVisibility(ESlateVisibility::HitTestInvisible);
    }

    void SetLabels(FString L, FLinearColor CL, FString R, FLinearColor CR)
    {
        LabelL.SetText(FText::FromString(L));
        LabelL.SetColorAndOpacity(FSlateColor(CL));
        LabelR.SetText(FText::FromString(R));
        LabelR.SetColorAndOpacity(FSlateColor(CR));
    }
}

UCLASS()
class URoutebookSubsystem : UScriptWorldSubsystem
{
    FString MapName;
    FString MapRaw;               // workshop maps: ghosts name the level ws_<id> while MapName is the map title
    TArray<FString> GhostSeen;    // ghost files already looked at this session (each is loaded once)
    TArray<int> GhostNoFile;      // ghost runs whose ghost file gave no path this session (plain memory, never saved)
    UVhRouteData Data;
    UVhRouteSettings Settings;

    // game signals
    float64 BaselineStat = 0;
    float64 BaselineLevelTime = 0;
    bool bBaselineSet = false;
    bool bClockSeen = false;
    float64 LastLive = 0;

    // current attempt
    bool bInAttempt = false;
    int SessionAttempts = 0;   // since this map was loaded
    int SessionResets = 0;
    int NextGate = 0;
    TArray<float64> GateTimes;
    TArray<FVector> TracePoints;
    TArray<float64> TraceTimes;
    float64 LastSplitTime = 0;
    int LastSplitIndex = -1;
    int LastRunId = -1;
    // checkpoint sweep: where the player was last frame and the IL clock then
    FVector PrevPos;
    float64 PrevLive = 0;
    bool bHavePrev = false;
    TArray<float64> GateMin;   // closest approach to each checkpoint this attempt (near-miss report)
    int AttemptLayout = 0;     // layout the attempt was started on: a checkpoint edit mid-run must not re-label it
    int AttemptGates = 0;      // checkpoints on that layout

    // HUD
    UTextBlock DeltaText;
    UTextBlock InfoText;
    // leaderboard line
    FString BoardText = "";
    TArray<int> BoardOthers;       // other players' times in ms, fastest first (top 201 of this map)
    int BoardMine = 0;             // your best known online time in ms (0 = not in the top 201)
    bool bBoardRead = false;
    FString DeltaLine = "";
    FLinearColor DeltaColour = FLinearColor(1, 1, 1, 1);
    FString Notice = "";
    float64 NoticeUntil = 0;

    // markers
    TArray<AVhGateMarker> Markers;
    TArray<AVhRadiusDot> RingDots;
    TArray<int> RingDotGate;   // which checkpoint each ring dot belongs to
    UStaticMesh CylinderMesh;
    UStaticMesh SphereMesh;
    UMaterialInterface ShapeMaterial;
    float64 NextFace = 0;

    // minimap
    UVhMiniMap Mini;
    int FeedMode = 0;               // 0 minimap, 1 live feed (keeps out of walls), 2 live feed (no clip)
    UVhLiveFeed Feed;
    AVhSplitCam FeedCam;
    UTextureRenderTarget2D FeedRT;
    float64 FeedYaw = 0;
    float64 FeedLast = 0;
    float64 FeedBase = 650;         // chase distance (Up / Down)
    float64 FeedSpin = 12;          // degrees per second around the player (Left / Right; 0 = still)
    float64 MiniZoom = 1;           // minimap: 1 = about 50 m across (Up / Down)
    TArray<FVector> Trail;
    float64 NextMini = 0;

    // menu
    UVhRouteMenu Menu;
    bool bMenuOpen = false;
    bool bOpenedAll = false;
    int Tab = VhrTab::Runs;
    int LastShownTab = -1;
    int FilterOnRuns = 0;
    int FilterOnAll = 0;
    bool bKeepGhostFilter = false;
    TArray<FString> GhostQueue;   // ghost files waiting to be imported, one per tick
    TArray<int> GhostQueueTiers;  // shared index tier of each queued file (RB_TIER_*)
    int GhostAdded = 0;
    int GhostFail = 0;
    int GhostOther = 0;
    int GhostShort = 0;
    int GhostFilesTotal = 0;
    bool GhostFixed = false;
    FString GhostFirstOther = "";
    FString GhostFirstErr = "";
    bool bGhostDiag = false;     // the ghost-import problem report was shown once
    int StatScroll = 0;          // STATS page: first day shown in the progress list (0 = newest)
    int SecScroll = 0;           // STATS page: first section shown in the free-time list
    int SortMode = 0;            // RUNS list: 0 newest, 1 fastest, 2 only runs with a note
    bool bNoteEdit = false;
    FString NoteBuf = "";
    int NoteRun = -1;
    bool bMapRoute = false;      // MAP tab route controls, set by keys / buttons, used in MenuKeys
    bool bMapNew = false;
    bool bMapDelRoute = false;
    bool bMapRecut = false;
    bool bMapSizeDn = false;
    bool bMapSizeUp = false;
    int MapRouteRow = -1;        // first row of the route list on the MAP tab (for clicks)
    int SelRun = 0;            // index into the newest-first run list
    int CmpRunId = -1;         // run marked for comparison (C on the RUNS page), -1 none
    int RunFilter = 0;         // 0 completed, 1 failed (restarted / left), 2 all
    int TimeFilter = 0;        // 0 all time, 1 today, 2 last 100
    bool bAllRoutes = false;   // false: only runs on the active route
    int HoverKey = -1;         // column * 100 + row under the mouse (ALL page)
    // Guided windows: 1 compare table, 2 replay, 3 new route from a run. Backspace / "Back" returns to the list.
    int View = 0;
    int ViewAId = -1;
    int ViewBId = -1;
    bool bPickCompare = false;         // waiting for the user to click the second run
    int PickIntent = 1;                // 1 compare table, 2 replay
    int PickBaseId = -1;
    int PreviewRunId = -1;
    bool bUsePreview = false;
    TArray<FVector> PreviewGates;
    bool bReplayPaused = false;
    float64 ReplaySpeed = 1.0;
    float64 ReplayLen = 0;
    TArray<int> AllLeftAct;    // what a click on each left-column row of the ALL page does
    int SelSection = 0;        // section being scanned / replayed
    bool bReplay = false;
    float64 ReplayT = 0;       // seconds since the start of the scanned section
    float64 LastReplayReal = 0;
    int SelRoute = 0;
    int SelGate = 0;
    int SelSetting = 0;
    int SettingScroll = 0;
    int Cursor = 0;            // index along the map's reference path
    bool bConfirmWipe = false;

    UFUNCTION()
    void HubBoardReady()
    {
        UVhBoardSubsystem Boards = UVhBoardSubsystem::Get();
        if (Boards == nullptr)
            return;
        MuRegister("Routebook", "Routebook", VHR_VERSION, "Checkpoint routes, splits and run history for every level, plus your leaderboard places.", Boards);
        if (!MuIsOff("Routebook"))
            MuAddAction("Routebook", "boards", "Leaderboards", "Your place on every map", n"HubOpenBoards");
        System::ClearTimer(this, "HubBoardReady");
    }

    UFUNCTION(BlueprintOverride)
    void OnWorldBeginPlay()
    {
        UVhBoardSubsystem Boards = UVhBoardSubsystem::Get();
        if (Boards != nullptr)
            MuRegister("Routebook", "Routebook", VHR_VERSION, "Checkpoint routes, splits and run history for every level, plus your leaderboard places.", Boards);
        else
            MuRegister("Routebook", "Routebook", VHR_VERSION, "Checkpoint routes, splits and run history for every level, plus your leaderboard places.", this);
        if (MuIsOff("Routebook"))
            return;
        if (Boards != nullptr)
            MuAddAction("Routebook", "boards", "Leaderboards", "Your place on every map", n"HubOpenBoards");
        else
            System::SetTimer(this, n"HubBoardReady", 0.25, true);
        MapName = Gameplay::GetCurrentLevelName(true);
        MapRaw = Gameplay::GetCurrentLevelName(false);
        if (MapName.Contains("MainMenu") || MapName.Len() == 0)
            return;
        Settings = LoadSettings();
        InitKeyPool();
        FeedMode = Settings.FeedMode;
        MiniZoom = Settings.MiniZoom;
        FeedBase = Settings.FeedBase;
        FeedSpin = Settings.FeedSpin;
        Data = LoadData();
        MigrateOldGhosts();
        CylinderMesh = Cast<UStaticMesh>(LoadObject(nullptr, "/Engine/BasicShapes/Cylinder.Cylinder"));
        SphereMesh = Cast<UStaticMesh>(LoadObject(nullptr, "/Engine/BasicShapes/Sphere.Sphere"));
        ShapeMaterial = Cast<UMaterialInterface>(LoadObject(nullptr, "/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"));
        SelRoute = Data.Active;
        ImportOldRuns();
        RebuildMarkers();
        System::SetTimer(this, n"Tick", 0.01, true);
        if (Settings.bHudBoard)
            BoardRequest();
    }

    // =========================================================================== leaderboard place
    // Read only: two downloads of Steam's public leaderboard pages when a map loads. Nothing is uploaded or written.

    void BoardRequest()
    {
        FVholumeDownloadBytesDelegate Done;
        Done.BindUFunction(this, n"BoardList");
        VholumeHttp::DownloadBytesFromUrl(1, "https://steamcommunity.com/stats/4131730/leaderboards/?xml=1", Done);
    }

    // The list of boards: find the one named like this map (workshop maps have none).
    UFUNCTION()
    void BoardList(int64 RequestId, bool bSuccess, const TArray<uint8>& Bytes)
    {
        if (!bSuccess)
            return;
        TArray<FString> Parts = String::ParseIntoArray(GhostReplayFile::BytesToString(Bytes), "<lbid>", true);
        FString Wanted = f"</lbid><name>{MapName}</name>";
        for (int i = 1; i < Parts.Num(); i++)
        {
            if (!Parts[i].Contains(Wanted))
                continue;
            TArray<FString> Head = String::ParseIntoArray(Parts[i], "</lbid>", true);
            FString Id = Head[0];
            FVholumeDownloadBytesDelegate Done;
            Done.BindUFunction(this, n"BoardEntries");
            VholumeHttp::DownloadBytesFromUrl(2, f"https://steamcommunity.com/stats/4131730/leaderboards/{Id}/?xml=1&start=1&end=201", Done);
            return;
        }
    }

    UFUNCTION()
    void BoardEntries(int64 RequestId, bool bSuccess, const TArray<uint8>& Bytes)
    {
        if (!bSuccess)
            return;
        int64 MyId = USIK_SharedFile::ConvertSteamIdToInt64(SIK_User::GetSteamIdPure());
        FString Me = f"{MyId}";
        TArray<FString> Parts = String::ParseIntoArray(GhostReplayFile::BytesToString(Bytes), "<entry>", true);
        BoardOthers.Empty();
        BoardMine = 0;
        for (int i = 1; i < Parts.Num(); i++)
        {
            FString Row = Parts[i].Replace("<steamid>", "").Replace("</steamid><score>", "|").Replace("</score><rank>", "|").Replace("</rank>", "|");
            TArray<FString> F = String::ParseIntoArray(Row, "|", true);
            if (F.Num() < 3)
                continue;
            int Score = String::Conv_StringToInt(F[1]);
            if (Score <= 0)
                continue;
            if (F[0] == Me)
                BoardMine = Score;
            else
                BoardOthers.Add(Score);
        }
        bBoardRead = BoardOthers.Num() > 0 || BoardMine > 0;
        BoardRefresh();
        // Steam's page can be an hour behind: a better saved best counts straight away
        int Saved = VhbGhostBestMs(MapName);
        if (Saved > 0 && (BoardMine == 0 || Saved <= BoardMine - 2))
            BoardFinished(Saved / 1000.0);
    }

    // Steam's page can be up to about an hour old, so a finish is applied to it here straight away.
    void BoardFinished(float64 Seconds)
    {
        if (!bBoardRead || Seconds <= 0)
            return;
        int Done = Ms(Seconds);
        int Last = BoardOthers.Num() > 0 ? BoardOthers[BoardOthers.Num() - 1] : 0;
        if (BoardMine > 0 ? Done < BoardMine : (BoardOthers.Num() < 200 || Done < Last))
        {
            BoardMine = Done;
            BoardRefresh();
        }
    }

    void BoardRefresh()
    {
        BoardText = "";
        if (!bBoardRead)
            return;
        int Mine = BoardMine;
        if (Mine <= 0 && Data.Routes[Data.Active].PbRunId >= 0)
            Mine = Math::RoundToInt(Data.Routes[Data.Active].PbTime * 1000.0);
        int Rank = 1;
        for (int i = 0; i < BoardOthers.Num(); i++)
        {
            if (BoardOthers[i] < Mine)
                Rank++;
        }
        if (Mine <= 0 || Rank > 200)
        {
            if (BoardOthers.Num() < 200)
                return;
            if (Mine > 0)
            {
                FString Gap = SecondsText((Mine - BoardOthers[199] + 1) / 1000.0);
                BoardText = f"top 200 -{Gap}";
            }
            else
            {
                FString Cut = TimeText(BoardOthers[199] / 1000.0);
                BoardText = f"top 200: {Cut}";
            }
            return;
        }
        if (Rank == 1)
        {
            BoardText = "#1";
            return;
        }
        int Target = Rank - 1;                   // inside the top 10: the next place up
        bool bBand = Rank > 10;
        if (Rank > 100)
            Target = 100;
        else if (Rank > 50)
            Target = 50;
        else if (Rank > 20)
            Target = 20;
        else if (Rank > 10)
            Target = 10;
        if (Target > BoardOthers.Num())
            return;
        FString Need = SecondsText((Mine - BoardOthers[Target - 1] + 1) / 1000.0);
        if (bBand)
            BoardText = f"#{Rank}  top {Target} -{Need}";
        else
            BoardText = f"#{Rank}  #{Target} -{Need}";
    }

    // =========================================================================== data

    UVhRouteSettings LoadSettings()
    {
        UVhRouteSettings S = Cast<UVhRouteSettings>(Gameplay::LoadGameFromSlot("VhRouteSettingsV4", 0));
        if (S == nullptr)
            S = Cast<UVhRouteSettings>(Gameplay::CreateSaveGameObject(TSubclassOf<USaveGame>(UVhRouteSettings::StaticClass())));
        return S;
    }

    void SaveSettings()
    {
        Gameplay::SaveGameToSlot(Settings, "VhRouteSettingsV4", 0);
    }

    UVhRouteData LoadData()
    {
        UVhRouteData D = Cast<UVhRouteData>(Gameplay::LoadGameFromSlot("VhRoutesV4_" + MapName, 0));
        if (D == nullptr)
            D = Cast<UVhRouteData>(Gameplay::CreateSaveGameObject(TSubclassOf<USaveGame>(UVhRouteData::StaticClass())));
        D.Map = MapName;
        if (D.Routes.Num() == 0)
        {
            FVhRoute R;
            R.Name = "Route 1";
            D.Routes.Add(R);
            D.Active = 0;
        }
        if (D.Active < 0 || D.Active >= D.Routes.Num())
            D.Active = 0;
        // Route ids: once per save, old runs find their route by name; afterwards runs match by id.
        if (D.NextRouteId < 1)
            D.NextRouteId = 1;
        for (int r = 0; r < D.Routes.Num(); r++)
        {
            if (D.Routes[r].Id < 0)
                D.Routes[r].Id = D.NextRouteId++;
        }
        for (int i = 0; i < D.Runs.Num(); i++)
        {
            if (D.Runs[i].RouteId >= 0)
                continue;
            for (int r = 0; r < D.Routes.Num(); r++)
            {
                if (D.Routes[r].Name == D.Runs[i].Route)
                {
                    D.Runs[i].RouteId = D.Routes[r].Id;
                    break;
                }
            }
        }
        if (D.Counted == 0)
        {
            // First load with the counters: start from the runs already saved (downloaded ghosts are not attempts).
            D.TotalAttempts = 0;
            D.TotalResets = 0;
            for (int i = 0; i < D.Runs.Num(); i++)
            {
                if (D.Runs[i].Outcome == "Ghost")
                    continue;
                D.TotalAttempts++;
                if (D.Runs[i].Outcome != "Completed")
                    D.TotalResets++;
            }
            D.Counted = 1;
        }
        // Heal saves whose NextRunId sits behind a saved run id (imported or copied runs).
        for (int i = 0; i < D.Runs.Num(); i++)
        {
            if (D.Runs[i].Id >= D.NextRunId)
                D.NextRunId = D.Runs[i].Id + 1;
        }
        return D;
    }

    void SaveData()
    {
        // Ghost runs never keep a path in the slot: it lives in their ghost file (Run_<id>.gz) and is loaded on demand
        // (EnsureGhostPath). Also strips paths older saves still hold, so a lazily loaded path is never written back.
        for (int i = 0; i < Data.Runs.Num(); i++)
        {
            if (Data.Runs[i].Outcome == "Ghost")
            {
                Data.Runs[i].Points.Empty();
                Data.Runs[i].Times.Empty();
            }
        }
        Gameplay::SaveGameToSlot(Data, "VhRoutesV4_" + MapName, 0);
    }

    // Older saves stored a copy of every ghost's path and only its time in Splits: work out the gate splits once from
    // that copy (what Retime used to do), then drop the copy - the ghost file is the original.
    void MigrateOldGhosts()
    {
        for (int i = 0; i < Data.Runs.Num(); i++)
        {
            if (Data.Runs[i].Outcome != "Ghost")
                continue;
            if (Data.Runs[i].Points.Num() > 1)
            {
                for (int r = 0; r < Data.Routes.Num(); r++)
                {
                    if (!IsOnRoute(Data.Runs[i], r) || Data.Runs[i].LayoutVersion != Data.Routes[r].LayoutVersion)
                        continue;
                    if (Data.Runs[i].Splits.Num() != Data.Routes[r].Gates.Num() + 1)
                        Data.Runs[i].Splits = MatchRun(i, r);
                    break;
                }
            }
            Data.Runs[i].Points.Empty();
            Data.Runs[i].Times.Empty();
        }
        // Older saves have no span holder ids: fill them from the saved bests so the first prune keeps those runs.
        for (int r = 0; r < Data.Routes.Num(); r++)
            FillOldSpanIds(r);
    }

    void FillOldSpanIds(int R)
    {
        int N = Data.Routes[R].SpanFrom.Num();
        if (Data.Routes[R].SpanBestId.Num() == N && Data.Routes[R].SpanRunBestId.Num() == N)
            return;
        Data.Routes[R].SpanBestId.Empty();
        Data.Routes[R].SpanRunBestId.Empty();
        for (int s = 0; s < N; s++)
        {
            Data.Routes[R].SpanBestId.Add(-1);
            Data.Routes[R].SpanRunBestId.Add(-1);
        }
        int Sections = Data.Routes[R].Gates.Num() + 1;
        for (int r = 0; r < Data.Runs.Num(); r++)
        {
            if (!IsOnRoute(Data.Runs[r], R) || Data.Runs[r].LayoutVersion != Data.Routes[R].LayoutVersion)
                continue;
            TArray<float64> S = RunSplits(r, R);
            if (S.Num() != Sections)
                continue;
            bool bDone = Data.Runs[r].Outcome == "Completed";
            int PrevNode = 0;
            float64 PrevT = 0;
            for (int k = 0; k < Sections; k++)
            {
                if (S[k] < 0)
                    continue;
                if (k == Sections - 1 && !bDone)
                    continue;
                float64 SpanT = S[k] - PrevT;
                for (int s = 0; s < N; s++)
                {
                    if (Data.Routes[R].SpanFrom[s] != PrevNode || Data.Routes[R].SpanTo[s] != k + 1)
                        continue;
                    if (Data.Routes[R].SpanBestId[s] < 0 && Data.Routes[R].SpanBest[s] >= 0 && Math::Abs(Data.Routes[R].SpanBest[s] - SpanT) < 0.0001)
                        Data.Routes[R].SpanBestId[s] = Data.Runs[r].Id;
                    if (bDone && Data.Routes[R].SpanRunBestId[s] < 0 && Data.Routes[R].SpanRunBest[s] >= 0 && Math::Abs(Data.Routes[R].SpanRunBest[s] - SpanT) < 0.0001)
                        Data.Routes[R].SpanRunBestId[s] = Data.Runs[r].Id;
                    break;
                }
                PrevNode = k + 1;
                PrevT = S[k];
            }
        }
    }

    // Appends one line to the spool ring. Load-modify-save inside one call, so a crash between the two saves cannot lose or
    // duplicate a line: a full chunk is rolled over on the NEXT append, whatever the head says.
    void SpoolAppend(FString Line)
    {
        UVhSpoolHead Hd = Cast<UVhSpoolHead>(Gameplay::LoadGameFromSlot("VhSpoolHead", 0));
        if (Hd == nullptr)
            Hd = Cast<UVhSpoolHead>(Gameplay::CreateSaveGameObject(TSubclassOf<USaveGame>(UVhSpoolHead::StaticClass())));
        if (Hd == nullptr)
            return;
        int Cn = Hd.Chunk;
        int Slot = Cn % 256;
        FString SlotName = f"VhSpool_{Slot}";
        FString Mark = f"H|1|{Cn}";
        UVhSpoolChunk Ck = Cast<UVhSpoolChunk>(Gameplay::LoadGameFromSlot(SlotName, 0));
        bool bNewChunk = false;
        if (Ck != nullptr && Ck.Entries.Num() >= 256 && Ck.Entries[0] == Mark)
        {
            // the open chunk is full (the head save was lost or this is the roll-over): open the next one
            Cn++;
            Hd.Chunk = Cn;
            SlotName = f"VhSpool_{Cn % 256}";
            Mark = f"H|1|{Cn}";
            Ck = nullptr;
            bNewChunk = true;
        }
        if (Ck == nullptr || Ck.Entries.Num() == 0 || Ck.Entries[0] != Mark)
        {
            // empty, or an older lap of the ring: start this chunk fresh
            Ck = Cast<UVhSpoolChunk>(Gameplay::CreateSaveGameObject(TSubclassOf<USaveGame>(UVhSpoolChunk::StaticClass())));
            if (Ck == nullptr)
                return;
            Ck.Entries.Empty();
            Ck.Entries.Add(Mark);
        }
        Ck.Entries.Add(Line);
        if (!Gameplay::SaveGameToSlot(Ck, SlotName, 0))
            return;
        if (bNewChunk || Ck.Entries.Num() == 2)
            Gameplay::SaveGameToSlot(Hd, "VhSpoolHead", 0);
    }

    void LogHistory(FString Line)
    {
        SpoolAppend(Line);
        UVhRouteHistory H = Cast<UVhRouteHistory>(Gameplay::LoadGameFromSlot("VhRouteHistoryV4", 0));
        if (H == nullptr)
            H = Cast<UVhRouteHistory>(Gameplay::CreateSaveGameObject(TSubclassOf<USaveGame>(UVhRouteHistory::StaticClass())));
        if (H == nullptr)
            return;
        H.Entries.Add(Line);
        int Keep = VHR_HISTORY_MIN;
        if (Settings != nullptr)
            Keep = Settings.HistoryKeep;
        Keep = Math::Max(VHR_HISTORY_MIN, Math::Min(VHR_HISTORY_MAX, Keep));
        if (H.Entries.Num() > Keep)
        {
            // keep the newest lines only: the log is export-only and nothing reads it back
            TArray<FString> Kept;
            for (int i = H.Entries.Num() - Keep; i < H.Entries.Num(); i++)
                Kept.Add(H.Entries[i]);
            H.Entries = Kept;
        }
        Gameplay::SaveGameToSlot(H, "VhRouteHistoryV4", 0);
    }

    int FindRun(int Id)
    {
        for (int i = 0; i < Data.Runs.Num(); i++)
        {
            if (Data.Runs[i].Id == Id)
                return i;
        }
        return -1;
    }

    // Which route a run belongs to. Old saves (no RouteId) only know the name.
    bool IsOnRoute(FVhRun Run, int R)
    {
        if (Run.RouteId >= 0)
            return Run.RouteId == Data.Routes[R].Id;
        return Run.Route == Data.Routes[R].Name;
    }

    // Where (0..1) the straight move P0 -> P1 first enters the sphere (G, R); -1 if it never does.
    // Sweeping the whole move means fast movement cannot jump over a small checkpoint between frames.
    float64 SweepEntry(FVector P0, FVector P1, FVector G, float64 R)
    {
        FVector D = P1 - P0;
        FVector F = P0 - G;
        float64 C = F.DotProduct(F) - R * R;
        if (C <= 0)
            return 0;                          // already inside at the start of the move
        float64 A = D.DotProduct(D);
        if (A < 0.0001)
            return -1;
        float64 B = 2.0 * F.DotProduct(D);
        float64 Disc = B * B - 4.0 * A * C;
        if (Disc < 0)
            return -1;
        float64 T = (-B - Math::Sqrt(Disc)) / (2.0 * A);
        if (T < 0 || T > 1)
            return -1;
        return T;
    }

    // Closest distance between the move P0 -> P1 and the point G.
    float64 SegDist(FVector P0, FVector P1, FVector G)
    {
        FVector D = P1 - P0;
        float64 A = D.DotProduct(D);
        float64 T = A < 0.0001 ? 0.0 : Math::Clamp((G - P0).DotProduct(D) / A, 0.0, 1.0);
        return (P0 + D * T - G).Size();
    }

    // Gate times for a recorded path, with the same sweep as live runs: each gate is reached where the path
    // between two samples enters its sphere, the time interpolated between the samples. In order; missed = -1.
    // The finish time is appended.
    TArray<float64> MatchRun(int RunIdx, int RouteIdx)
    {
        TArray<float64> Out;
        int Start = 1;
        int NumPts = Data.Runs[RunIdx].Points.Num();
        float64 Rad = Data.Routes[RouteIdx].GateRadius;
        for (int g = 0; g < Data.Routes[RouteIdx].Gates.Num(); g++)
        {
            float64 Found = -1;
            FVector G = Data.Routes[RouteIdx].Gates[g];
            for (int p = Start; p < NumPts; p++)
            {
                float64 F = SweepEntry(Data.Runs[RunIdx].Points[p - 1], Data.Runs[RunIdx].Points[p], G, Rad);
                if (F < 0)
                    continue;
                float64 T0 = Data.Runs[RunIdx].Times[p - 1];
                Found = T0 + (Data.Runs[RunIdx].Times[p] - T0) * F;
                Start = p;
                break;
            }
            Out.Add(Found);
        }
        Out.Add(Data.Runs[RunIdx].Time);
        return Out;
    }

    // Splits of a run against a route: stored exact gate-hit times first, then reconstructed from path.
    TArray<float64> RunSplits(int RunIdx, int RouteIdx)
    {
        int Sections = Data.Routes[RouteIdx].Gates.Num() + 1;
        // Completed runs: gate splits + finish time
        if (Data.Runs[RunIdx].Splits.Num() == Sections)
            return Data.Runs[RunIdx].Splits;
        // Restarted runs: gate splits only, finish is unknown (-1)
        if (Data.Runs[RunIdx].Splits.Num() == Data.Routes[RouteIdx].Gates.Num())
        {
            TArray<float64> Out = Data.Runs[RunIdx].Splits;
            Out.Add(-1);
            return Out;
        }
        if (Data.Runs[RunIdx].Points.Num() > 1)
            return MatchRun(RunIdx, RouteIdx);
        TArray<float64> Empty;
        return Empty;
    }

    bool AllHit(TArray<float64> S)
    {
        if (S.Num() == 0)
            return false;
        for (int i = 0; i < S.Num(); i++)
        {
            if (S[i] < 0)
                return false;
        }
        return true;
    }

    // Work out PB, PB splits and both sets of best sections for a route, from the runs on its current layout.
    // Everything is cleared and rebuilt, so a layout change can never leave old bests showing.
    void Retime(int R)
    {
        int Sections = Data.Routes[R].Gates.Num() + 1;
        Data.Routes[R].PbTime = 0;
        Data.Routes[R].PbRunId = -1;
        Data.Routes[R].PbSplits.Empty();
        Data.Routes[R].Golds.Empty();
        Data.Routes[R].GoldRunIds.Empty();
        Data.Routes[R].RunGolds.Empty();
        Data.Routes[R].RunGoldRunIds.Empty();
        Data.Routes[R].SpanFrom.Empty();
        Data.Routes[R].SpanTo.Empty();
        Data.Routes[R].SpanBest.Empty();
        Data.Routes[R].SpanRunBest.Empty();
        Data.Routes[R].SpanBestId.Empty();
        Data.Routes[R].SpanRunBestId.Empty();
        for (int i = 0; i < Sections; i++)
        {
            Data.Routes[R].Golds.Add(0);
            Data.Routes[R].GoldRunIds.Add(-1);
            Data.Routes[R].RunGolds.Add(0);
            Data.Routes[R].RunGoldRunIds.Add(-1);
        }
        for (int r = 0; r < Data.Runs.Num(); r++)
        {
            // Only runs recorded on this route, against its current checkpoint layout, count.
            if (!IsOnRoute(Data.Runs[r], R))
                continue;
            if (Data.Runs[r].LayoutVersion != Data.Routes[R].LayoutVersion)
                continue;
            TArray<float64> S = RunSplits(r, R);
            if (S.Num() != Sections)
                continue;
            bool bDone = Data.Runs[r].Outcome == "Completed";
            // Spans between consecutive hit points (missed checkpoints are simply stepped over).
            int PrevNode = 0;
            float64 PrevT = 0;
            for (int k = 0; k < Sections; k++)
            {
                if (S[k] < 0)
                    continue;
                if (k == Sections - 1 && !bDone)
                    continue;
                AddSpan(R, PrevNode, k + 1, S[k] - PrevT, bDone, Data.Runs[r].Id);
                PrevNode = k + 1;
                PrevT = S[k];
            }
            // A section counts when both of its ends were hit - from any attempt, restarted or not.
            for (int k = 0; k < Sections; k++)
            {
                float64 From = k == 0 ? 0 : S[k - 1];
                if (S[k] < 0 || From < 0)
                    continue;
                float64 Sec = S[k] - From;
                if (Sec <= 0)
                    continue;
                if (Data.Routes[R].GoldRunIds[k] < 0 || Sec < Data.Routes[R].Golds[k])
                {
                    Data.Routes[R].Golds[k] = Sec;
                    Data.Routes[R].GoldRunIds[k] = Data.Runs[r].Id;
                }
                if (bDone && (Data.Routes[R].RunGoldRunIds[k] < 0 || Sec < Data.Routes[R].RunGolds[k]))
                {
                    Data.Routes[R].RunGolds[k] = Sec;
                    Data.Routes[R].RunGoldRunIds[k] = Data.Runs[r].Id;
                }
            }
            // PB: fastest completed run (its finish time is the game's own; missed checkpoints only leave gaps
            // in its splits).
            if (bDone && (Data.Routes[R].PbRunId < 0 || Data.Runs[r].Time < Data.Routes[R].PbTime))
            {
                Data.Routes[R].PbTime = Data.Runs[r].Time;
                Data.Routes[R].PbRunId = Data.Runs[r].Id;
                Data.Routes[R].PbSplits = S;
            }
        }
    }

    // Record a measured span (keep the fastest, separately for any attempt and for completed runs) and the run that holds it.
    void AddSpan(int R, int From, int To, float64 T, bool bDone, int RunId)
    {
        if (To <= From || T <= 0)
            return;
        int At = -1;
        for (int i = 0; i < Data.Routes[R].SpanFrom.Num(); i++)
        {
            if (Data.Routes[R].SpanFrom[i] == From && Data.Routes[R].SpanTo[i] == To)
            {
                At = i;
                break;
            }
        }
        if (At < 0)
        {
            Data.Routes[R].SpanFrom.Add(From);
            Data.Routes[R].SpanTo.Add(To);
            Data.Routes[R].SpanBest.Add(-1);
            Data.Routes[R].SpanRunBest.Add(-1);
            Data.Routes[R].SpanBestId.Add(-1);
            Data.Routes[R].SpanRunBestId.Add(-1);
            At = Data.Routes[R].SpanFrom.Num() - 1;
        }
        if (Data.Routes[R].SpanBest[At] < 0 || T < Data.Routes[R].SpanBest[At])
        {
            Data.Routes[R].SpanBest[At] = T;
            Data.Routes[R].SpanBestId[At] = RunId;
        }
        if (bDone && (Data.Routes[R].SpanRunBest[At] < 0 || T < Data.Routes[R].SpanRunBest[At]))
        {
            Data.Routes[R].SpanRunBest[At] = T;
            Data.Routes[R].SpanRunBestId[At] = RunId;
        }
    }

    // Fastest way to chain measured spans from point FromNode to the finish (-1 if not possible yet).
    // Single-section spans are the golds; spans across missed checkpoints fill gaps and are used when faster.
    float64 BestToFinish(int R, int FromNode, bool bRunsOnly)
    {
        int N = Data.Routes[R].Gates.Num() + 1;
        TArray<float64> Rest;
        for (int i = 0; i <= N; i++)
            Rest.Add(-1);
        Rest[N] = 0;
        for (int i = N - 1; i >= FromNode; i--)
        {
            for (int s = 0; s < Data.Routes[R].SpanFrom.Num(); s++)
            {
                if (Data.Routes[R].SpanFrom[s] != i)
                    continue;
                int To = Data.Routes[R].SpanTo[s];
                float64 W = bRunsOnly ? Data.Routes[R].SpanRunBest[s] : Data.Routes[R].SpanBest[s];
                if (W < 0 || To > N || Rest[To] < 0)
                    continue;
                if (Rest[i] < 0 || W + Rest[To] < Rest[i])
                    Rest[i] = W + Rest[To];
            }
        }
        return FromNode >= 0 && FromNode <= N ? Rest[FromNode] : -1;
    }

    // Every section has a best (from any attempt, or from completed runs only).
    bool GoldsComplete(int R)
    {
        if (Data.Routes[R].GoldRunIds.Num() != Data.Routes[R].Gates.Num() + 1)
            return false;
        for (int i = 0; i < Data.Routes[R].GoldRunIds.Num(); i++)
        {
            if (Data.Routes[R].GoldRunIds[i] == -1)
                return false;
        }
        return true;
    }

    bool RunGoldsComplete(int R)
    {
        if (Data.Routes[R].RunGoldRunIds.Num() != Data.Routes[R].Gates.Num() + 1)
            return false;
        for (int i = 0; i < Data.Routes[R].RunGoldRunIds.Num(); i++)
        {
            if (Data.Routes[R].RunGoldRunIds[i] < 0)
                return false;
        }
        return true;
    }

    float64 SumOfBest(int R)
    {
        float64 Sum = 0;
        for (int i = 0; i < Data.Routes[R].Golds.Num(); i++)
            Sum += Data.Routes[R].Golds[i];
        return Sum;
    }

    float64 SumOfRunBest(int R)
    {
        float64 Sum = 0;
        for (int i = 0; i < Data.Routes[R].RunGolds.Num(); i++)
            Sum += Data.Routes[R].RunGolds[i];
        return Sum;
    }

    // Path used to draw / edit a route: its reference run, else its PB, else the latest completed run.
    int RefRunIndex(int R)
    {
        int Idx = FindRun(Data.Routes[R].RefRunId);
        if (Idx >= 0 && Data.Runs[Idx].Points.Num() > 1)
            return Idx;
        Idx = FindRun(Data.Routes[R].PbRunId);
        if (Idx >= 0 && Data.Runs[Idx].Points.Num() > 1)
            return Idx;
        for (int i = Data.Runs.Num() - 1; i >= 0; i--)
        {
            if (Data.Runs[i].Outcome == "Completed" && Data.Runs[i].Points.Num() > 1)
                return i;
        }
        return -1;
    }

    // Cut a run into 10 equal-distance sections.
    void CutAutoGates(int R, int RunIdx)
    {
        int N = Data.Runs[RunIdx].Points.Num();
        if (N < 2)
            return;
        TArray<float64> Dist;
        Dist.Add(0);
        for (int i = 1; i < N; i++)
            Dist.Add(Dist[i - 1] + (Data.Runs[RunIdx].Points[i] - Data.Runs[RunIdx].Points[i - 1]).Size());
        float64 Total = Dist[N - 1];
        Data.Routes[R].Gates.Empty();
        int C = 1;
        for (int n = 1; n <= 9; n++)
        {
            float64 Target = Total * n / 10.0;
            while (C < N - 1 && Dist[C] < Target)
                C++;
            float64 Span = Dist[C] - Dist[C - 1];
            float64 F = Span > 0 ? (Target - Dist[C - 1]) / Span : 0;
            Data.Routes[R].Gates.Add(Data.Runs[RunIdx].Points[C - 1] + (Data.Runs[RunIdx].Points[C] - Data.Runs[RunIdx].Points[C - 1]) * F);
        }
        Data.Routes[R].bAuto = true;
        Data.Routes[R].RefRunId = Data.Runs[RunIdx].Id;
        Data.Routes[R].LayoutVersion++;      // new auto layout invalidates old golds/PB
    }

    // Progress of a world point along a run's path (index of the nearest sample).
    int Progress(int RunIdx, FVector P)
    {
        int Best = 0;
        float64 BestD = -1;
        for (int i = 0; i < Data.Runs[RunIdx].Points.Num(); i++)
        {
            float64 D = (Data.Runs[RunIdx].Points[i] - P).Size();
            if (BestD < 0 || D < BestD)
            {
                BestD = D;
                Best = i;
            }
        }
        return Best;
    }

    // Insert a gate in route order (by progress along the reference path when there is one).
    int InsertGate(int R, FVector P)
    {
        Data.Routes[R].bAuto = false;
        int Ref = RefRunIndex(R);
        int At = Data.Routes[R].Gates.Num();
        if (Ref >= 0)
        {
            int Mine = Progress(Ref, P);
            for (int g = 0; g < Data.Routes[R].Gates.Num(); g++)
            {
                if (Progress(Ref, Data.Routes[R].Gates[g]) > Mine)
                {
                    At = g;
                    break;
                }
            }
        }
        Data.Routes[R].Gates.Insert(P, At);
        return At;
    }

    // Keep the newest traces; always keep the paths of protected runs (Completed, or holding a PB / gold / span best / reference).
    void PruneTraces()
    {
        int Kept = 0;
        for (int i = Data.Runs.Num() - 1; i >= 0; i--)
        {
            if (Data.Runs[i].Points.Num() == 0)
                continue;
            bool bKeep = Kept < VHR_MAX_TRACES || RunProtected(i);
            if (bKeep)
                Kept++;
            else
            {
                Data.Runs[i].Points.Empty();
                Data.Runs[i].Times.Empty();
            }
        }
        // Over the cap: drop the oldest run that nothing depends on. Completed runs and the runs holding a PB / gold /
        // span best / reference are kept, otherwise PB, golds and sum of best slowly forget everything older than the
        // last VHR_MAX_RUNS attempts (#85). Lifetime counters are kept separately and never change here.
        while (Data.Runs.Num() > VHR_MAX_RUNS)
        {
            int At = -1;
            for (int i = 0; i < Data.Runs.Num(); i++)
            {
                if (!RunProtected(i))
                {
                    At = i;
                    break;
                }
            }
            if (At < 0)
                break;
            int GoneId = Data.Runs[At].Id;
            Data.Runs.RemoveAt(At);
            DeleteRunGhost(GoneId);
        }
    }

    bool RunProtected(int i)
    {
        if (Data.Runs[i].Outcome == "Completed")
            return true;
        int Id = Data.Runs[i].Id;
        for (int r = 0; r < Data.Routes.Num(); r++)
        {
            if (Data.Routes[r].PbRunId == Id || Data.Routes[r].RefRunId == Id)
                return true;
            if (Data.Routes[r].GoldRunIds.Contains(Id) || Data.Routes[r].RunGoldRunIds.Contains(Id))
                return true;
            if (Data.Routes[r].SpanBestId.Contains(Id) || Data.Routes[r].SpanRunBestId.Contains(Id))
                return true;
        }
        return false;
    }

    // Import of runs that fell out of the save (#85): a copy of the older save put into the slot
    // "VhRoutesV4_<map>_import" (see RESTORE-OLD-RUNS.cmd) is merged in. Imported: every completed run, and restarted runs that hold a
    // section faster than the current gold (unless it is under 90% of the best completed section: impossible, a skipped checkpoint).
    // Then everything is retimed and the import slot is deleted.
    void ImportOldRuns()
    {
        UVhRouteData Old = Cast<UVhRouteData>(Gameplay::LoadGameFromSlot("VhRoutesV4_" + MapName + "_import", 0));
        if (Old == nullptr || Old.Routes.Num() == 0 || Data.Routes.Num() == 0)
            return;
        if (Old.Routes[0].LayoutVersion != Data.Routes[0].LayoutVersion)
        {
            Gameplay::DeleteGameInSlot("VhRoutesV4_" + MapName + "_import", 0);
            return;
        }
        int Sections = Data.Routes[0].Gates.Num() + 1;
        TArray<int> Have;
        for (int i = 0; i < Data.Runs.Num(); i++)
            Have.Add(Data.Runs[i].Id);
        int Added = 0;
        for (int i = 0; i < Old.Runs.Num(); i++)
        {
            if (Have.Contains(Old.Runs[i].Id) || Old.Runs[i].LayoutVersion != Data.Routes[0].LayoutVersion || Old.Runs[i].Outcome == "Ghost")
                continue;
            bool bTake = Old.Runs[i].Outcome == "Completed";
            if (!bTake)
            {
                TArray<float64> S = Old.Runs[i].Splits;
                while (S.Num() < Sections)
                    S.Add(-1);
                for (int k = 0; k < Sections && k < S.Num(); k++)
                {
                    float64 From = k == 0 ? 0 : S[k - 1];
                    if (S[k] < 0 || From < 0)
                        continue;
                    float64 Sec = S[k] - From;
                    float64 Gold = k < Data.Routes[0].Golds.Num() ? Data.Routes[0].Golds[k] : 0;
                    float64 RunGold = k < Data.Routes[0].RunGolds.Num() ? Data.Routes[0].RunGolds[k] : 0;
                    if (Gold > 0 && Sec > 0 && Sec < Gold - 0.0005 && (RunGold <= 0 || Sec >= 0.9 * RunGold))
                        bTake = true;
                }
            }
            if (!bTake)
                continue;
            FVhRun Copy = Old.Runs[i];
            // The import save can carry the other save's route ids: match this save's route by name instead.
            Copy.RouteId = -1;
            for (int r = 0; r < Data.Routes.Num(); r++)
            {
                if (Data.Routes[r].Name == Copy.Route)
                {
                    Copy.RouteId = Data.Routes[r].Id;
                    break;
                }
            }
            if (!(Copy.Outcome == "Completed" && (Data.Routes[0].PbRunId < 0 || Copy.Time < Data.Routes[0].PbTime)))
            {
                Copy.Points.Empty();
                Copy.Times.Empty();
            }
            Data.Runs.Insert(Copy, Added);
            Have.Add(Copy.Id);
            // never let a later run reuse an imported id
            if (Copy.Id >= Data.NextRunId)
                Data.NextRunId = Copy.Id + 1;
            Added++;
        }
        for (int r = 0; r < Data.Routes.Num(); r++)
            Retime(r);
        SaveData();
        Gameplay::DeleteGameInSlot("VhRoutesV4_" + MapName + "_import", 0);
    }

    // =========================================================================== main loop

    float64 LastFrameTime = -1;

    UFUNCTION()
    void Tick()
    {
        if (Data == nullptr)
            return;
        // Timers faster than the frame rate are called several times per frame; do the work once.
        float64 Now = Gameplay::GetRealTimeSeconds();
        if (Now == LastFrameTime)
            return;
        LastFrameTime = Now;
        MenuTick();
        WatchTick(Now);
        ShowcaseTick(Now);
        if (bTT)
        {
            TrialKeys();
            TrialTick(Gameplay::GetPlayerPawn(0));
            FaceMarkers();
            TrialHud();
            return;
        }

        UNewVholumeGameInstance GI = Cast<UNewVholumeGameInstance>(Gameplay::GetGameInstance());
        if (GI == nullptr)
            return;
        APawn Pawn = Gameplay::GetPlayerPawn(0);

        float64 LevelTime = GI.LastLevelTimer.GetTotalSeconds();
        if (!bBaselineSet)
        {
            BaselineStat = GI.LastCompletionStatTime;
            BaselineLevelTime = LevelTime;
            bBaselineSet = true;
        }
        if (GI.LastCompletionStatTime != BaselineStat || LevelTime != BaselineLevelTime)
        {
            BaselineStat = GI.LastCompletionStatTime;
            BaselineLevelTime = LevelTime;
            if (bInAttempt)
                FinishAttempt(LevelTime);
            BoardFinished(LevelTime);
            LastLive = 0;
            bClockSeen = false;
        }

        if (GI.IsRunClockActive())
            bClockSeen = true;
        float64 Live = bClockSeen ? GI.GetTimer().GetTotalSeconds() : 0;
        if (Live < LastLive - 0.05 && bInAttempt)
            EndAttempt("Restarted", LastLive);
        if (!bInAttempt && GI.IsRunClockActive() && Live > 0 && Live < 1.0)
            StartAttempt();
        LastLive = Live;

        if (bInAttempt && Pawn != nullptr)
        {
            FVector Pos = Pawn.GetActorLocation();
            if (TraceTimes.Num() == 0 || Live - TraceTimes[TraceTimes.Num() - 1] >= 0.1)
            {
                TracePoints.Add(Pos);
                TraceTimes.Add(Live);
            }
            if (!bHavePrev)
            {
                PrevPos = Pos;
                PrevLive = Live;
                bHavePrev = true;
            }
            CheckGates(PrevPos, Pos, PrevLive, Live);
            PrevPos = Pos;
            PrevLive = Live;
        }
        if (Pawn != nullptr)
        {
            FVector Here = Pawn.GetActorLocation();
            if (Trail.Num() == 0 || (Here - Trail[Trail.Num() - 1]).Size() > 40)
            {
                Trail.Add(Here);
                if (Trail.Num() > 700)
                    Trail.RemoveAt(0);
            }
        }
        FaceMarkers();
        UpdateHud();
        if (FeedMode == 3)
        {
            if (Mini != nullptr)
                Mini.SetVisibility(ESlateVisibility::Collapsed);
            if (Feed != nullptr)
                Feed.SetVisibility(ESlateVisibility::Collapsed);
        }
        else if (FeedMode > 0)
        {
            if (Mini != nullptr)
                Mini.SetVisibility(ESlateVisibility::Collapsed);
            FeedTick(Pawn);
        }
        else
        {
            if (Feed != nullptr)
                Feed.SetVisibility(ESlateVisibility::Collapsed);
            UpdateMini(Pawn);
        }
    }

    // Arrows during play (menu closed, not watching a ghost): zoom the minimap or the chase cam, spin the chase cam.
    void CornerKeys(APlayerController PC)
    {
        bool kUp = PollKey(PC, EKeys::Up, 28, true);
        bool kDown = PollKey(PC, EKeys::Down, 29, true);
        bool kLeft = PollKey(PC, EKeys::Left, 30, true);
        bool kRight = PollKey(PC, EKeys::Right, 31, true);
        if (kUp || kDown || kLeft || kRight)
            CornerChanged();
        if (FeedMode == 0)
        {
            if (kUp) MiniZoom = Math::Max(MiniZoom * 0.8, 0.2);
            if (kDown) MiniZoom = Math::Min(MiniZoom * 1.25, 8.0);
            if (kUp || kDown)
            {
                NextMini = 0;
                int M = Math::RoundToInt(50 * MiniZoom);
                Flash(f"Minimap {M} m across");
            }
            return;
        }
        if (kUp) FeedBase = Math::Max(FeedBase * 0.85, 150.0);
        if (kDown) FeedBase = Math::Min(FeedBase * 1.18, 3000.0);
        if (kLeft) FeedSpin = Math::Max(FeedSpin - 6, -60.0);
        if (kRight) FeedSpin = Math::Min(FeedSpin + 6, 60.0);
        if (kUp || kDown)
        {
            int D = Math::RoundToInt(FeedBase / 100);
            Flash(f"Chase cam {D} m away");
        }
        if (kLeft || kRight)
        {
            int Sp = Math::RoundToInt(FeedSpin);
            Flash(Sp == 0 ? "Chase cam still" : f"Chase cam spin {Sp} deg/s");
        }
    }

    // Chase camera: circles slowly around the player, behind and above, looking down at about 35 degrees.
    // Mode 1 pulls the camera in front of any wall between it and the player; mode 2 goes straight through.
    void FeedTick(APawn Pawn)
    {
        if (Pawn == nullptr || !Settings.bMiniMap)
        {
            if (Feed != nullptr)
                Feed.SetVisibility(ESlateVisibility::Collapsed);
            return;
        }
        if (FeedCam == nullptr)
        {
            FeedRT = Rendering::CreateRenderTarget2D(512, 512);
            FeedCam = Cast<AVhSplitCam>(SpawnActor(AVhSplitCam::StaticClass(), Pawn.GetActorLocation(), FRotator(0, 0, 0)));
            if (FeedCam == nullptr || FeedRT == nullptr)
                return;
            FeedCam.Cap.TextureTarget = FeedRT;
            FeedCam.Cap.FOVAngle = 75;
            FeedCam.Cap.CaptureSource = ESceneCaptureSource::SCS_FinalColorLDR;
            LookLikeGhostView(FeedCam);
            FeedYaw = Pawn.GetActorRotation().Yaw + 180;
        }
        if (Feed == nullptr)
        {
            Feed = Cast<UVhLiveFeed>(WidgetBlueprint::CreateWidget(TSubclassOf<UUserWidget>(UVhLiveFeed::StaticClass()), Gameplay::GetPlayerController(0)));
            Feed.Build(FeedRT);
            Feed.AddToViewport(200);
        }
        Feed.SetVisibility(ESlateVisibility::HitTestInvisible);
        Feed.Tag.SetText(FText::FromString(FeedMode == 1 ? "LIVE   Shift+" + KeyName(Settings.KeyCorner) : "LIVE  no clip   Shift+" + KeyName(Settings.KeyCorner)));
        Feed.Tag.SetColorAndOpacity(FSlateColor(VhrTheme::Accent(Settings.Theme)));

        float64 Now = Gameplay::GetRealTimeSeconds();
        float64 Dt = FeedLast > 0 ? Math::Min(Now - FeedLast, 0.1) : 0.0;
        FeedLast = Now;
        FeedYaw += Dt * FeedSpin;
        if (FeedYaw > 360)
            FeedYaw -= 360;
        FVector Target = Pawn.GetActorLocation() + FVector(0, 0, 40);
        float64 Pitch = -35;
        FRotator Look = FRotator(Pitch, FeedYaw, 0);
        // Keeps the chosen distance but drifts gently in and out around it (about 8%, every ~10 s).
        float64 Dist = FeedBase * (1.0 + 0.08 * Math::Sin(Now * 0.6));
        FVector Want = Target - Look.Vector() * Dist;
        if (FeedMode == 1)
        {
            TArray<AActor> Ignore;
            Ignore.Add(Pawn);
            FHitResult Hit;
            if (System::LineTraceSingle(Target, Want, ETraceTypeQuery::Visibility, false, Ignore, EDrawDebugTrace::None, Hit, true))
                Want = Hit.Location + (Target - Want).GetSafeNormal() * 30;
        }
        FHitResult Moved;
        FeedCam.SetActorLocationAndRotation(Want, Look, false, Moved, false);
    }

    // =========================================================================== attempts

    void StartAttempt()
    {
        bInAttempt = true;
        AttemptLayout = Data.Routes[Data.Active].LayoutVersion;
        AttemptGates = Data.Routes[Data.Active].Gates.Num();
        NextGate = 0;
        GateTimes.Empty();
        TracePoints.Empty();
        TraceTimes.Empty();
        LastSplitTime = 0;
        LastSplitIndex = -1;
        DeltaLine = "";
        bHavePrev = false;
        GateMin.Empty();
        for (int g = 0; g < Data.Routes[Data.Active].Gates.Num(); g++)
            GateMin.Add(1.0e12);
        ColourMarkers();
    }

    // Live checkpoint check for this frame's move P0 -> P1 (IL clock T0 -> T1).
    // In order: the next checkpoint always wins when the move reaches it. A later one (up to 2 ahead) only counts
    // when the move reaches it and the next one is not reached - the skipped ones are recorded as missed (-1).
    // Several checkpoints can be passed in one fast move; each gets its own interpolated time, in order.
    void CheckGates(FVector P0, FVector P1, float64 T0, float64 T1)
    {
        int A = Data.Active;
        // Checkpoints were edited during this attempt: it keeps the layout it started on, so stop
        // measuring against the new one (indices no longer line up).
        if (Data.Routes[A].LayoutVersion != AttemptLayout)
            return;
        int Gates = Data.Routes[A].Gates.Num();
        float64 Rad = Data.Routes[A].GateRadius;
        for (int g = NextGate; g < Gates && g < GateMin.Num(); g++)
            GateMin[g] = Math::Min(GateMin[g], SegDist(P0, P1, Data.Routes[A].Gates[g]));
        float64 Used = 0;
        bool bChanged = false;
        for (int Guard = 0; Guard < 8 && NextGate < Gates; Guard++)
        {
            int HitK = -1;
            float64 HitF = 2.0;
            for (int k = NextGate; k < Gates && k < NextGate + 3; k++)
            {
                float64 F = SweepEntry(P0, P1, Data.Routes[A].Gates[k], Rad);
                if (F < 0 || F < Used)
                    continue;
                if (k == NextGate)
                {
                    HitK = k;
                    HitF = F;
                    break;
                }
                if (HitK < 0 || F < HitF)
                {
                    HitK = k;
                    HitF = F;
                }
            }
            if (HitK < 0)
                break;
            float64 T = T0 + (T1 - T0) * HitF;
            while (GateTimes.Num() < HitK)
                GateTimes.Add(-1);
            GateTimes.Add(T);
            ShowSplit(HitK, T);
            NextGate = HitK + 1;
            Used = HitF;
            bChanged = true;
        }
        if (bChanged)
            ColourMarkers();
    }

    // Missed checkpoints this attempt that the path came close to: "Missed 3 by 1.2 m" (nothing is moved).
    FString NearMisses()
    {
        int A = Data.Active;
        FString Out = "";
        float64 Rad = Data.Routes[A].GateRadius;
        for (int g = 0; g < Data.Routes[A].Gates.Num() && g < GateMin.Num(); g++)
        {
            bool bHit = g < GateTimes.Num() && GateTimes[g] >= 0;
            if (bHit || GateMin[g] > Rad * 3.0 || GateMin[g] >= 1.0e11)
                continue;
            int No = g + 1;
            float64 By = (GateMin[g] - Rad) / 100.0;
            int Dm = Math::FloorToInt(By * 10.0 + 0.5);
            int Whole = Math::FloorToInt(Dm / 10.0);
            int Tenth = Dm - Whole * 10;
            if (Out.Len() > 0)
                Out += ", ";
            Out += f"{No} by {Whole}.{Tenth} m";
        }
        return Out;
    }

    void ShowSplit(int Sec, float64 T)
    {
        int A = Data.Active;
        int Sections = Data.Routes[A].Gates.Num() + 1;
        int Shown = Sec + 1;
        FString Label = f"{Shown}/{Sections}";
        bool bPrevOk = LastSplitIndex == Sec - 1;      // both ends of this section were hit
        float64 SectionTime = T - LastSplitTime;
        bool bHaveGolds = Data.Routes[A].GoldRunIds.Num() == Sections;
        bool bGold = bPrevOk && bHaveGolds && Data.Routes[A].GoldRunIds[Sec] != -1 && SectionTime < Data.Routes[A].Golds[Sec];
        // Live: a beaten (or first-ever) section becomes the best right away, so SoB/BPT update as you run.
        // Retime at the end of the attempt rebuilds everything from the saved runs and confirms it.
        if (bPrevOk && bHaveGolds && SectionTime > 0 && (Data.Routes[A].GoldRunIds[Sec] == -1 || SectionTime < Data.Routes[A].Golds[Sec]))
        {
            Data.Routes[A].Golds[Sec] = SectionTime;
            Data.Routes[A].GoldRunIds[Sec] = -2;
        }
        // The span since the last point hit (one section, or several after a missed checkpoint) - live.
        AddSpan(A, LastSplitIndex + 1, Sec + 1, SectionTime, false, -2);
        if (Data.Routes[A].PbSplits.Num() == Sections && Data.Routes[A].PbSplits[Sec] > 0)
        {
            FString DeltaStr = SignedTime(T - Data.Routes[A].PbSplits[Sec]);
            DeltaLine = f"{DeltaStr}  {Label}";
            DeltaColour = bGold ? VhrGold() : (T <= Data.Routes[A].PbSplits[Sec] ? VhrGreen() : VhrRed());
        }
        else
        {
            FString TimeStr = TimeText(T);
            DeltaLine = f"{TimeStr}  {Label}";
            DeltaColour = bGold ? VhrGold() : VhrWhite();
        }
        LastSplitTime = T;
        LastSplitIndex = Sec;
    }

    FVhRun MakeRun(FString Outcome, float64 T)
    {
        FVhRun Run;
        Run.Id = Data.NextRunId;
        Data.NextRunId++;
        Run.RouteId = Data.Routes[Data.Active].Id;
        Run.Route = Data.Routes[Data.Active].Name;
        Run.Outcome = Outcome;
        Run.Time = T;
        Run.Utc = FDateTime::UtcNow().ToString();
        Run.Splits = GateTimes;
        Run.LayoutVersion = Data.Routes[Data.Active].LayoutVersion;
        return Run;
    }

    void FinishAttempt(float64 Final)
    {
        int A = Data.Active;
        // Saved against the layout the attempt was run on. Editing checkpoints mid-run bumps the route's
        // layout, and the old splits must not be padded or stamped with the new one.
        bool bLayoutChanged = Data.Routes[A].LayoutVersion != AttemptLayout;
        while (GateTimes.Num() < AttemptGates)
            GateTimes.Add(-1);
        bool bHadPb = !bLayoutChanged && Data.Routes[A].PbRunId >= 0;
        if (!bLayoutChanged)
            ShowSplit(Data.Routes[A].Gates.Num(), Final);
        APawn Pawn = Gameplay::GetPlayerPawn(0);
        if (Pawn != nullptr)
        {
            TracePoints.Add(Pawn.GetActorLocation());
            TraceTimes.Add(Final);
        }
        // Missed gates stay at -1 (not a hit). No automatic gate movement:
        // checkpoint layouts stay intentional; ordinary misses never invalidate history.
        // A run on an edited layout is never the PB of the new one, so "PB only" does not keep it.
        bool bStore = Settings.TrackMode != 2 || (!bLayoutChanged && (Data.Routes[A].PbRunId < 0 || Final < Data.Routes[A].PbTime));
        if (!bStore)
        {
            // Run tracking is set to PB only: counted as an attempt, not stored.
            Data.TotalAttempts++;
            SessionAttempts++;
            bInAttempt = false;
            SaveData();
            if (bMenuOpen)
                RefreshMenu();
            return;
        }
        FVhRun Run = MakeRun("Completed", Final);
        Run.LayoutVersion = AttemptLayout;   // the layout the attempt was run on, not the edited one
        Run.Splits.Add(Final);
        Run.Points = TracePoints;
        Run.Times = TraceTimes;
        Data.Runs.Add(Run);
        Data.TotalAttempts++;
        SessionAttempts++;
        LastRunId = Run.Id;
        int RunIdx = Data.Runs.Num() - 1;
        SaveRunGhost(Run.Id);

        if (!bLayoutChanged && Data.Routes[A].Gates.Num() == 0 && Data.Routes[A].bAuto)
        {
            CutAutoGates(A, RunIdx);
            Data.Runs[RunIdx].LayoutVersion = Data.Routes[A].LayoutVersion;
            bInAttempt = false;
            RebuildMarkers();       // show the new checkpoints straight away
            Flash("Route mapped: 10 sections from this run");
        }
        Retime(A);
        // Near misses are only reported - checkpoints are never moved automatically.
        FString Miss = bLayoutChanged ? "" : NearMisses();
        FString Msg = "";
        if (Data.Routes[A].PbRunId == Run.Id)
            Msg = bHadPb ? "NEW PB" : "First time on this route";
        if (Miss.Len() > 0)
            Msg = Msg.Len() > 0 ? f"{Msg}  -  missed checkpoint {Miss}" : f"Missed checkpoint {Miss} (move it on the MAP page if it is off)";
        if (Msg.Len() > 0)
            Flash(Msg);
        PruneTraces();
        SaveData();
        LogAttempt(Run);
        bInAttempt = false;
        RebuildMarkers();
        if (bMenuOpen)
            RefreshMenu();
    }

    void EndAttempt(FString Outcome, float64 At)
    {
        int A = Data.Active;
        while (GateTimes.Num() < AttemptGates)
            GateTimes.Add(-1);
        // Missed gates stay at -1 (not a hit). No automatic gate movement:
        // checkpoint layouts stay intentional; ordinary misses never invalidate history.
        if (Settings.TrackMode != 0)
        {
            // Run tracking keeps finished runs or the PB only: a reset is counted, not stored.
            Data.TotalAttempts++;
            Data.TotalResets++;
            SessionAttempts++;
            SessionResets++;
            bInAttempt = false;
            DeltaLine = "";
            ColourMarkers();
            SaveData();
            if (bMenuOpen)
                RefreshMenu();
            return;
        }
        FVhRun Run = MakeRun(Outcome, At);
        Run.LayoutVersion = AttemptLayout;   // the layout the attempt was run on, not the edited one
        if (Settings.bKeepFailed && TracePoints.Num() > 1)
        {
            Run.Points = TracePoints;
            Run.Times = TraceTimes;
        }
        Data.Runs.Add(Run);
        Data.TotalAttempts++;
        Data.TotalResets++;
        SessionAttempts++;
        SessionResets++;
        LastRunId = Run.Id;
        LogAttempt(Run);
        Retime(A);            // rebuild span holders before pruning
        PruneTraces();
        SaveData();
        bInAttempt = false;
        DeltaLine = "";
        ColourMarkers();
        if (bMenuOpen)
            RefreshMenu();
    }

    void LogAttempt(FVhRun Run)
    {
        FString S = "";
        for (int i = 0; i < Run.Splits.Num(); i++)
        {
            if (i > 0)
                S += ";";
            int V = Ms(Run.Splits[i]);
            S += f"{V}";
        }
        int Gates = Data.Routes[Data.Active].Gates.Num();
        int IlMs = Ms(Run.Time);
        FString RouteName = Run.Route.Replace("|", "_").Replace(";", "_");
        FString Outcome = Run.Outcome;
        FString Utc = Run.Utc;
        LogHistory(f"v1|ATTEMPT|{MapName}|{RouteName}|{Outcome}|{IlMs}|{S}|{Gates}|{Utc}");
    }

    // =========================================================================== keys

    // The keys Routebook's own shortcuts can be set to (Settings > Keys). Built from keys already used elsewhere.
    TArray<FKey> KeyPool;
    TArray<FString> KeyNames;
    int ListenKey = -1;                 // settings row id waiting for a key press (30..35), -1 none
    TArray<bool> ListenWas;
    float64 CornerSaveAt = -1;

    void InitKeyPool()
    {
        KeyPool.Empty();
        KeyNames.Empty();
        KeyPool.Add(EKeys::F3); KeyNames.Add("F3");
        KeyPool.Add(EKeys::F4); KeyNames.Add("F4");
        KeyPool.Add(EKeys::F5); KeyNames.Add("F5");
        KeyPool.Add(EKeys::F6); KeyNames.Add("F6");
        KeyPool.Add(EKeys::F7); KeyNames.Add("F7");
        KeyPool.Add(EKeys::F8); KeyNames.Add("F8");
        KeyPool.Add(EKeys::F9); KeyNames.Add("F9");
        KeyPool.Add(EKeys::F10); KeyNames.Add("F10");
        KeyPool.Add(EKeys::A); KeyNames.Add("A");
        KeyPool.Add(EKeys::B); KeyNames.Add("B");
        KeyPool.Add(EKeys::C); KeyNames.Add("C");
        KeyPool.Add(EKeys::D); KeyNames.Add("D");
        KeyPool.Add(EKeys::E); KeyNames.Add("E");
        KeyPool.Add(EKeys::F); KeyNames.Add("F");
        KeyPool.Add(EKeys::G); KeyNames.Add("G");
        KeyPool.Add(EKeys::H); KeyNames.Add("H");
        KeyPool.Add(EKeys::I); KeyNames.Add("I");
        KeyPool.Add(EKeys::J); KeyNames.Add("J");
        KeyPool.Add(EKeys::K); KeyNames.Add("K");
        KeyPool.Add(EKeys::L); KeyNames.Add("L");
        KeyPool.Add(EKeys::M); KeyNames.Add("M");
        KeyPool.Add(EKeys::N); KeyNames.Add("N");
        KeyPool.Add(EKeys::O); KeyNames.Add("O");
        KeyPool.Add(EKeys::P); KeyNames.Add("P");
        KeyPool.Add(EKeys::Q); KeyNames.Add("Q");
        KeyPool.Add(EKeys::R); KeyNames.Add("R");
        KeyPool.Add(EKeys::S); KeyNames.Add("S");
        KeyPool.Add(EKeys::T); KeyNames.Add("T");
        KeyPool.Add(EKeys::U); KeyNames.Add("U");
        KeyPool.Add(EKeys::V); KeyNames.Add("V");
        KeyPool.Add(EKeys::W); KeyNames.Add("W");
        KeyPool.Add(EKeys::X); KeyNames.Add("X");
        KeyPool.Add(EKeys::Y); KeyNames.Add("Y");
        KeyPool.Add(EKeys::Z); KeyNames.Add("Z");
        KeyPool.Add(EKeys::Zero); KeyNames.Add("0");
        KeyPool.Add(EKeys::One); KeyNames.Add("1");
        KeyPool.Add(EKeys::Two); KeyNames.Add("2");
        KeyPool.Add(EKeys::Three); KeyNames.Add("3");
        KeyPool.Add(EKeys::Four); KeyNames.Add("4");
        KeyPool.Add(EKeys::Five); KeyNames.Add("5");
        KeyPool.Add(EKeys::Six); KeyNames.Add("6");
        KeyPool.Add(EKeys::Seven); KeyNames.Add("7");
        KeyPool.Add(EKeys::Eight); KeyNames.Add("8");
        KeyPool.Add(EKeys::Nine); KeyNames.Add("9");
        KeyPool.Add(EKeys::Insert); KeyNames.Add("Insert");
        KeyPool.Add(EKeys::Home); KeyNames.Add("Home");
        KeyPool.Add(EKeys::PageUp); KeyNames.Add("PageUp");
        KeyPool.Add(EKeys::PageDown); KeyNames.Add("PageDown");
        KeyPool.Add(EKeys::Period); KeyNames.Add("Period");
        KeyPool.Add(EKeys::Hyphen); KeyNames.Add("Hyphen");
    }

    FKey KeyOf(int Idx)
    {
        int I = Math::Max(0, Math::Min(Idx, KeyPool.Num() - 1));
        return KeyPool[I];
    }

    FString KeyName(int Idx)
    {
        int I = Math::Max(0, Math::Min(Idx, KeyNames.Num() - 1));
        return KeyNames[I];
    }

    int KeySetting(int Id)
    {
        if (Id == 30) return Settings.KeyMenu;
        if (Id == 31) return Settings.KeyTrial;
        if (Id == 32) return Settings.KeyCorner;
        if (Id == 33) return Settings.KeyShow;
        if (Id == 34) return Settings.KeyGate1;
        return Settings.KeyGate2;
    }

    // Which settings row already has this key (-1 = free). Except = the row being changed.
    int KeyOwner(int Idx, int Except)
    {
        for (int Id = 30; Id <= 35; Id++)
            if (Id != Except && KeySetting(Id) == Idx)
                return Id;
        return -1;
    }

    // Keys the open menu reads itself: pages 1-6, PageUp/PageDown, row select Home/Insert,
    // and the RUNS / MAP letters.
    bool IsMenuControl(int Idx)
    {
        FString K = KeyName(Idx);
        return K == "1" || K == "2" || K == "3" || K == "4" || K == "5" || K == "6"
            || K == "PageUp" || K == "PageDown" || K == "Home" || K == "Insert"
            || K == "C" || K == "P" || K == "F" || K == "S" || K == "N" || K == "R" || K == "A";
    }

    void StartListen(int Id)
    {
        ListenKey = Id;
        ListenWas.Empty();
        APlayerController PC = Gameplay::GetPlayerController(0);
        for (int i = 0; i < KeyPool.Num(); i++)
            ListenWas.Add(PC != nullptr && PC.IsInputKeyDown(KeyPool[i]));
        Flash("Press the new key   (Esc cancels)");
    }

    // The next key pressed becomes the shortcut. Returns true while waiting (the menu does nothing else meanwhile).
    bool ListenForKey(APlayerController PC)
    {
        if (ListenKey < 0)
            return false;
        if (PollKey(PC, EKeys::Escape, 19, false))
        {
            ListenKey = -1;
            Flash("Key not changed");
            RefreshMenu();
            return true;
        }
        for (int i = 0; i < KeyPool.Num(); i++)
        {
            bool bDown = PC.IsInputKeyDown(KeyPool[i]);
            bool bNew = bDown && !ListenWas[i];
            ListenWas[i] = bDown;
            if (!bNew)
                continue;
            FString Got = KeyNames[i];
            int Owner = KeyOwner(i, ListenKey);
            if (Owner >= 0)
            {
                FString Used = SettingLabel(Owner);
                Flash(f"{Got} is already {Used} - press another key   (Esc cancels)");
                continue;
            }
            if ((ListenKey == 30 || ListenKey == 31) && IsMenuControl(i))
            {
                // The menu reads this key itself, so the shortcut would never fire while it is open.
                Flash(f"{Got} is a menu key - press another key   (Esc cancels)");
                continue;
            }
            if (ListenKey == 30) Settings.KeyMenu = i;
            if (ListenKey == 31) Settings.KeyTrial = i;
            if (ListenKey == 32) Settings.KeyCorner = i;
            if (ListenKey == 33) Settings.KeyShow = i;
            if (ListenKey == 34) Settings.KeyGate1 = i;
            if (ListenKey == 35) Settings.KeyGate2 = i;
            ListenKey = -1;
            SaveSettings();
            Flash(f"Key set to {KeyNames[i]}");
            RefreshMenu();
            return true;
        }
        return true;
    }

    // The corner view (minimap / chase cam) and its zoom are kept between levels; saved a moment after the last change.
    void CornerChanged()
    {
        CornerSaveAt = Gameplay::GetRealTimeSeconds() + 1.0;
    }

    // Own edge detection from IsInputKeyDown: reliable no matter when in the frame we run.
    TArray<bool> KeyWasDown;
    TArray<float64> KeyRepeatAt;

    bool PollKey(APlayerController PC, FKey Key, int Slot, bool bRepeat)
    {
        while (KeyWasDown.Num() <= Slot)
        {
            KeyWasDown.Add(false);
            KeyRepeatAt.Add(0);
        }
        bool bDown = PC.IsInputKeyDown(Key);
        bool bHit = false;
        float64 Now = Gameplay::GetRealTimeSeconds();
        if (bDown && !KeyWasDown[Slot])
        {
            bHit = true;
            KeyRepeatAt[Slot] = Now + 0.35;
        }
        else if (bDown && bRepeat && Now >= KeyRepeatAt[Slot])
        {
            bHit = true;
            KeyRepeatAt[Slot] = Now + 0.06;
        }
        KeyWasDown[Slot] = bDown;
        return bHit;
    }

    // =========================================================================== time trial mode
    // F7 (or the "Time trial mode" button) stands Routebook down: no attempts, checkpoints, minimap or
    // saving. Two temporary gates are set from the menu; touching gate 1 starts a timer (again = restart),
    // touching gate 2 stops it. Nothing is stored. F7 again brings Routebook back exactly as it was.

    bool bTT = false;
    FVector TTG1;
    FVector TTG2;
    bool bTTHas1 = false;
    bool bTTHas2 = false;
    float64 TTRadius = 300;
    int TTState = 0;               // 0 waiting for gate 1, 1 running, 2 stopped (time shown)
    float64 TTStart = 0;
    float64 TTLast = -1;
    float64 TTBest = -1;
    bool bTTLastBest = false;
    FVector TTPrev;
    float64 TTPrevT = 0;
    bool bTTPrevSet = false;
    bool bTTIn1 = false;
    bool bTTIn2 = false;

    // Called by another mod: open the runs list (optionally on Downloaded ghosts). The menu must already be open.
    void OpenRunsFromHub(bool bGhosts)
    {
        Tab = VhrTab::Runs;
        bKeepGhostFilter = bGhosts;
        SetFilter(bGhosts ? 3 : 0);
        RefreshMenu();
    }

    void ToggleTrial()
    {
        if (bTT)
            ExitTrial();
        else
            EnterTrial();
        if (bMenuOpen)
            RefreshMenu();
    }

    void EnterTrial()
    {
        bTT = true;
        // Routebook stands down: drop any attempt in progress without recording it.
        bInAttempt = false;
        bClockSeen = false;
        LastLive = 0;
        TTState = 0;
        bTTPrevSet = false;
        if (Mini != nullptr)
            Mini.SetVisibility(ESlateVisibility::Collapsed);
        RebuildMarkers();
        Flash("Time trial on - Routebook is paused");
    }

    void ExitTrial()
    {
        bTT = false;
        // Re-baseline so nothing that happened during the trial is taken for a Routebook attempt.
        bBaselineSet = false;
        bInAttempt = false;
        bClockSeen = false;
        LastLive = 0;
        DeltaLine = "";
        RebuildMarkers();
        Flash("Routebook is back");
    }

    void TrialBuildMarkers()
    {
        if (Settings == nullptr || CylinderMesh == nullptr)
            return;
        for (int g = 0; g < 2; g++)
        {
            bool bHas = g == 0 ? bTTHas1 : bTTHas2;
            if (!bHas)
                continue;
            FVector G = g == 0 ? TTG1 : TTG2;
            AVhGateMarker M = Cast<AVhGateMarker>(SpawnActor(AVhGateMarker::StaticClass(), G, FRotator::ZeroRotator));
            if (M != nullptr)
            {
                M.Setup(CylinderMesh, SphereMesh, ShapeMaterial, g + 1, true, float32(TTRadius));
                Markers.Add(M);
            }
            if (SphereMesh != nullptr)
            {
                for (int d = 0; d < VHR_RING_DOTS; d++)
                {
                    float64 Ang = 6.283185307 * d / VHR_RING_DOTS;
                    FVector P = G + FVector(Math::Cos(Ang) * TTRadius, Math::Sin(Ang) * TTRadius, 0);
                    AVhRadiusDot Dot = Cast<AVhRadiusDot>(SpawnActor(AVhRadiusDot::StaticClass(), P, FRotator::ZeroRotator));
                    if (Dot == nullptr)
                        continue;
                    Dot.Setup(SphereMesh, ShapeMaterial);
                    RingDots.Add(Dot);
                    RingDotGate.Add(g);
                }
            }
        }
        TrialColour();
    }

    // Gate 1 green, gate 2 red. Markers were added in order (gate 1 first when both are set).
    void TrialColour()
    {
        int Idx = 0;
        for (int g = 0; g < 2; g++)
        {
            bool bHas = g == 0 ? bTTHas1 : bTTHas2;
            if (!bHas)
                continue;
            if (Idx < Markers.Num() && Markers[Idx] != nullptr)
                Markers[Idx].SetColour(g == 0 ? VhrGreen() : VhrRed());
            Idx++;
        }
        for (int d = 0; d < RingDots.Num(); d++)
        {
            if (RingDots[d] != nullptr)
                RingDots[d].SetColour(RingDotGate[d] == 0 ? VhrGreen() : VhrRed());
        }
    }

    void StateLoaded()
    {
        if (!bTT)
            return;
        bTTPrevSet = false;
        TrialStart(System::GetGameTimeInSeconds());
    }

    // Trial mode hotkeys (menu closed): V = checkpoint 1 here, B = checkpoint 2 here
    void TrialKeys()
    {
        APlayerController PC = Gameplay::GetPlayerController(0);
        if (PC == nullptr || bMenuOpen)
            return;
        if (PollKey(PC, KeyOf(Settings.KeyGate1), 35, false))
            SetTrialGate(0);
        if (PollKey(PC, KeyOf(Settings.KeyGate2), 36, false))
            SetTrialGate(1);
    }

    void TrialStart(float64 At)
    {
        TTState = 1;
        TTStart = At;
    }

    void TrialStop(float64 At)
    {
        if (TTState != 1)
            return;
        float64 Elapsed = At - TTStart;
        TTLast = Elapsed;
        bTTLastBest = TTBest < 0 || Elapsed < TTBest;
        if (bTTLastBest)
            TTBest = Elapsed;
        TTState = 2;
    }

    void TrialTick(APawn Pawn)
    {
        if (Pawn == nullptr)
            return;
        FVector P1 = Pawn.GetActorLocation();
        float64 T1 = System::GetGameTimeInSeconds();
        if (!bTTPrevSet || (P1 - TTPrev).Size() > 1500.0)
        {
            // First frame, or a jump of 15 m+ in one frame (respawn at an in-game checkpoint): a running
            // timer is dropped and the "already inside" state is taken from the new spot.
            if (bTTPrevSet && TTState == 1)
                TTState = 0;
            TTPrev = P1;
            TTPrevT = T1;
            bTTPrevSet = true;
            bTTIn1 = bTTHas1 && (P1 - TTG1).Size() <= TTRadius;
            bTTIn2 = bTTHas2 && (P1 - TTG2).Size() <= TTRadius;
            return;
        }
        FVector P0 = TTPrev;
        float64 T0 = TTPrevT;
        float64 F1 = -1;
        float64 F2 = -1;
        if (bTTHas1 && !bTTIn1)
            F1 = SweepEntry(P0, P1, TTG1, TTRadius);
        if (bTTHas2 && !bTTIn2)
            F2 = SweepEntry(P0, P1, TTG2, TTRadius);
        float64 Span = T1 - T0;
        if (F1 >= 0 && F2 >= 0 && F2 < F1)
        {
            TrialStop(T0 + Span * F2);            // finished first, then went back through the start
            TrialStart(T0 + Span * F1);
        }
        else
        {
            if (F1 >= 0)
                TrialStart(T0 + Span * F1);
            if (F2 >= 0)
                TrialStop(T0 + Span * F2);
        }
        bTTIn1 = bTTHas1 && (P1 - TTG1).Size() <= TTRadius;
        bTTIn2 = bTTHas2 && (P1 - TTG2).Size() <= TTRadius;
        TTPrev = P1;
        TTPrevT = T1;
    }

    void TrialHud()
    {
        CheckHudHost();
        if (DeltaText == nullptr || DeltaText.GetParent() == nullptr)
            AttachHud();
        if (DeltaText == nullptr || InfoText == nullptr)
            return;
        bool bShow = Settings.bHud && !bMenuOpen;
        DeltaText.SetVisibility(bShow ? ESlateVisibility::HitTestInvisible : ESlateVisibility::Collapsed);
        InfoText.SetVisibility(bShow ? ESlateVisibility::HitTestInvisible : ESlateVisibility::Collapsed);
        if (!bShow)
            return;
        float64 Now = System::GetGameTimeInSeconds();
        FString Line1 = "";
        FLinearColor C1 = VhrWhite();
        if (Now < NoticeUntil)
        {
            Line1 = Notice;
            C1 = VhrTheme::Accent(Settings.Theme);
        }
        else if (TTState == 1)
            Line1 = TimeText(Now - TTStart);
        else if (TTState == 2)
        {
            Line1 = TimeText(TTLast);
            C1 = bTTLastBest ? VhrGold() : VhrGreen();
        }
        DeltaText.SetText(FText::FromString(Line1));
        DeltaText.SetColorAndOpacity(FSlateColor(C1));
        FString Info = "TIME TRIAL";
        if (!bTTHas1 || !bTTHas2)
        {
            FString Gate1Key = KeyName(Settings.KeyGate1);
            FString Gate2Key = KeyName(Settings.KeyGate2);
            FString MenuKey = KeyName(Settings.KeyMenu);
            Info += f"   {Gate1Key} = checkpoint 1, {Gate2Key} = checkpoint 2 (or the menu, {MenuKey})";
        }
        else if (TTState == 0)
            Info += "   go through checkpoint 1";
        else if (TTState == 1)
            Info += "   running - go through checkpoint 2";
        else
            Info += "   stopped - checkpoint 1 restarts";
        if (TTBest >= 0)
        {
            FString BestStr = TimeText(TTBest);
            Info += f"   best {BestStr}";
        }
        FString TrialKey = KeyName(Settings.KeyTrial);
        Info += f"   {TrialKey} = back to Routebook";
        InfoText.SetText(FText::FromString(Info));
    }

    void SetTrialGate(int Which)
    {
        APawn Pawn = Gameplay::GetPlayerPawn(0);
        if (Pawn == nullptr)
            return;
        if (Which == 0)
        {
            TTG1 = Pawn.GetActorLocation();
            bTTHas1 = true;
        }
        else
        {
            TTG2 = Pawn.GetActorLocation();
            bTTHas2 = true;
        }
        TTState = 0;
        bTTPrevSet = false;
        RebuildMarkers();
        Flash(Which == 0 ? "Checkpoint 1 set here" : "Checkpoint 2 set here");
    }

    void TrialButton(int B)
    {
        if (B == 0 || B == 1)
            SetTrialGate(B);
        if (B == 2)
        {
            bTTHas1 = false;
            bTTHas2 = false;
            TTState = 0;
            TTLast = -1;
            TTBest = -1;
            bTTPrevSet = false;
            RebuildMarkers();
            Flash("Checkpoints cleared");
        }
        if (B == 3 || B == 4)
        {
            TTRadius = B == 3 ? Math::Max(TTRadius - 50.0, 100.0) : Math::Min(TTRadius + 50.0, 1500.0);
            bTTPrevSet = false;
            RebuildMarkers();
        }
        if (B == 5)
            ExitTrial();
        RefreshMenu();
    }

    void PageTrial(FLinearColor Accent)
    {
        Menu.SetLine(Menu.Left[0], "Routebook is paused: no timer, no checkpoints, no minimap, nothing is saved.", VhrGrey());
        FString S1 = bTTHas1 ? "set" : "not set";
        FString S2 = bTTHas2 ? "set" : "not set";
        float64 RadM = TTRadius / 100.0;
        FString RadStr = SecondsText(RadM).Replace("s", "");
        Menu.SetLine(Menu.Left[2], f"Checkpoint 1 (starts the timer)   {S1}", bTTHas1 ? VhrGreen() : VhrWhite());
        Menu.SetLine(Menu.Left[3], f"Checkpoint 2 (stops the timer)    {S2}", bTTHas2 ? VhrRed() : VhrWhite());
        Menu.SetLine(Menu.Left[4], f"Checkpoint size                   {RadStr} m", VhrWhite());
        if (TTLast >= 0)
        {
            FString L = TimeText(TTLast);
            Menu.SetLine(Menu.Left[6], f"Last time                         {L}", VhrWhite());
        }
        if (TTBest >= 0)
        {
            FString Bst = TimeText(TTBest);
            Menu.SetLine(Menu.Left[7], f"Best this session                 {Bst}", VhrGold());
        }
        Menu.SetLine(Menu.Left[10], "How it works", Accent);
        Menu.SetLine(Menu.Left[11], "1. Stand where the timer should start, press 1 (or click Set checkpoint 1 here).", VhrGrey());
        Menu.SetLine(Menu.Left[12], "2. Walk to the end spot, press 2 (or click Set checkpoint 2 here).", VhrGrey());
        Menu.SetLine(Menu.Left[13], "3. Close the menu. Touching checkpoint 1 starts the timer, checkpoint 2 stops it.", VhrGrey());
        Menu.SetLine(Menu.Left[14], "4. Touching checkpoint 1 again restarts it. Respawning at an in-game checkpoint cancels a running timer.", VhrGrey());
        Menu.SetLine(Menu.Left[15], "5. To try new spots: Clear both, then set two new ones.", VhrGrey());
        Menu.SetLine(Menu.Footer, "1 set checkpoint 1   2 set checkpoint 2   3 clear both   4 / 5 size   6 or F7 back to Routebook", VhrGrey());
        Menu.SetLine(Menu.Footer2, "F6 / Backspace  close this menu", VhrGrey());
    }

    bool bPrimeKeys = false;
    float64 LastMenuTick = -1;
    int PendingBtn = -1;       // a delete button waiting for its confirming second click

    // Called from the world timer (playing) and from the menu widget's Tick (works while paused).
    void MenuTick()
    {
        if (Data == nullptr || Settings == nullptr)
            return;
        float64 Now = Gameplay::GetRealTimeSeconds();
        if (Now == LastMenuTick)
            return;
        LastMenuTick = Now;
        PumpGhostImport();
        if (bMenuOpen && bReplay)
        {
            if (!bReplayPaused)
            {
                ReplayT += Math::Min(Now - LastReplayReal, 0.1) * ReplaySpeed;
                if (ReplayT >= ReplayLen)
                {
                    ReplayT = ReplayLen;
                    bReplayPaused = true;
                }
            }
            RefreshMenu();
        }
        LastReplayReal = Now;
        // Esc while our menu is open: the game's own pause takes over. When the game resumes from it,
        // close our menu and make sure our world pause is gone too (the game already restarted its timer).
        ANewParkourCharacter PcSync = Cast<ANewParkourCharacter>(Gameplay::GetPlayerPawn(0));
        bool bGamePause = PcSync != nullptr && PcSync.IsGamePaused();
        if (bMenuOpen && bGamePause)
            bSawGamePause = true;
        if (bMenuOpen && ((bSawGamePause && !bGamePause) || (bWePaused && !Gameplay::IsGamePaused())))
        {
            if (bWePaused && Gameplay::IsGamePaused())
                Gameplay::SetGamePaused(false);
            HandMenuToGame();
            return;
        }
        HandleKeys();
        if (bMenuOpen && !bPrimeKeys)
            MenuMouse();
    }

    // Mouse position in menu-panel coordinates (the panel is centred on the screen).
    FVector2D MenuLocal()
    {
        FVector2D VS = WidgetLayout::GetViewportSize();
        float64 Sc = WidgetLayout::GetViewportScale();
        if (Sc <= 0.01)
            Sc = 1.0;
        FVector2D M = WidgetLayout::GetMousePositionOnViewport();
        return FVector2D(M.X - (VS.X / Sc - VHR_MENU_W) * 0.5, M.Y - (VS.Y / Sc - VHR_MENU_H) * 0.5);
    }

    int WheelDir(APlayerController PC)
    {
        if (PC.WasInputKeyJustPressed(EKeys::MouseScrollUp))
            return -1;
        if (PC.WasInputKeyJustPressed(EKeys::MouseScrollDown))
            return 1;
        return 0;
    }

    TArray<FString> ButtonLabels()
    {
        TArray<FString> B;
        if (bTT)
        {
            B.Add("1  Set checkpoint 1 here");
            B.Add("2  Set checkpoint 2 here");
            B.Add("3  Clear both");
            B.Add("4  Size -");
            B.Add("5  Size +");
            B.Add("6  Back to Routebook (F7)");
            return B;
        }
        if (View == 1)
        {
            B.Add("Replay this");
            B.Add(WatchLabel(true));
            B.Add("Pick another");
            B.Add("Back");
            return B;
        }
        if (View == 2)
        {
            B.Add(bReplay && !bReplayPaused ? "Pause (P)" : "Play (P)");
            B.Add("Slower");
            B.Add("Faster");
            B.Add("Restart");
            B.Add("Compare table");
            B.Add(WatchLabel(true));
            B.Add("Back");
            return B;
        }
        if (View == 3)
        {
            B.Add("Create route");
            B.Add("Back");
            return B;
        }
        if (Tab == VhrTab::All)
        {
            B.Add(bPickCompare ? "Cancel pick" : "Compare");
            B.Add("Replay");
            B.Add("Route from run");
            B.Add("Set reference");
            B.Add(PendingBtn == 4 ? "Sure? Click" : "Delete run");
            B.Add(WatchLabel(false));
        }
        else if (Tab == VhrTab::Runs)
        {
            B.Add("Sort: " + SortName() + " (S)");
            B.Add(PendingBtn == 1 ? "Sure? Click" : "Delete run");
            B.Add(bPickCompare ? "Cancel pick" : "Compare (C)");
            B.Add("Replay (P)");
            B.Add("Route from run");
            B.Add("Filter: " + FilterName());
        }
        else if (Tab == VhrTab::Map)
        {
            B.Add("Add checkpoint");
            B.Add("Move to cursor");
            B.Add("Remove");
            B.Add("Next route (R)");
            B.Add("New route (N)");
            B.Add(PendingBtn == 2 ? "Sure? Click" : "Delete route");
        }
        else if (Tab == VhrTab::Routes)
        {
            B.Add("Make active");
            B.Add("New route");
            B.Add(PendingBtn == 2 ? "Sure? Click" : "Delete route");
            B.Add("Re-cut 10");
            B.Add("Size -");
            B.Add("Size +");
        }
        B.Add("Time trial (F7)");
        return B;
    }

    int ButtonAt(FVector2D L)
    {
        if (L.Y < VHR_BTN_Y || L.Y > VHR_BTN_Y + VHR_BTN_H)
            return -1;
        int Count = ButtonLabels().Num();
        for (int i = 0; i < Count; i++)
        {
            float64 X0 = 28 + i * VHR_BTN_GAP;
            if (L.X >= X0 && L.X <= X0 + VHR_BTN_W)
                return i;
        }
        return -1;
    }

    bool InClose(FVector2D L)
    {
        return L.X >= VHR_MENU_W - 170 && L.X <= VHR_MENU_W - 28 && L.Y >= 16 && L.Y <= 50;
    }

    void ClickButton(int B, int WasPending, bool bShift)
    {
        if (View != 0)
        {
            ViewButton(B);
            return;
        }
        if (bTT)
        {
            TrialButton(B);
            return;
        }
        if (B == ButtonLabels().Num() - 1)
        {
            ToggleTrial();
            return;
        }
        if (Tab == VhrTab::All)
        {
            if (B == 0) ClickCompare();
            if (B == 1) ReplayEntry();
            if (B == 2) RouteEntry();
            if (B == 3) MenuKeys(Tab, bShift, false, false, false, false, true, false, false, false);
            if (B == 4)
            {
                if (WasPending != 4)
                    PendingBtn = 4;
                else
                    MenuKeys(Tab, bShift, false, false, false, false, false, true, false, false);
            }
            if (B == 5) WatchGhost();
        }
        else if (Tab == VhrTab::Runs)
        {
            if (B == 0)
            {
                SortMode = (SortMode + 1) % 3;
                SelRun = 0;
            }
            if (B == 1)
            {
                if (WasPending != 1)
                    PendingBtn = 1;
                else
                    MenuKeys(Tab, bShift, false, false, false, false, false, true, false, false);
            }
            if (B == 2) ClickCompare();
            if (B == 3) ReplayEntry();
            if (B == 4) RouteEntry();
            if (B == 5) SetFilter((RunFilter + 1) % 3);
        }
        else if (Tab == VhrTab::Map)
        {
            if (B == 0) MenuKeys(Tab, bShift, false, false, false, false, true, false, false, false);
            if (B == 1) MenuKeys(Tab, bShift, false, false, false, false, false, false, true, false);
            if (B == 2) MenuKeys(Tab, bShift, false, false, false, false, false, true, false, false);
            if (B == 3)
            {
                bMapRoute = true;
                MenuKeys(Tab, bShift, false, false, false, false, false, false, false, false);
            }
            if (B == 4)
            {
                bMapNew = true;
                MenuKeys(Tab, bShift, false, false, false, false, false, false, false, false);
            }
            if (B == 5)
            {
                if (WasPending != 2)
                    PendingBtn = 2;
                else
                {
                    bMapDelRoute = true;
                    MenuKeys(Tab, bShift, false, false, false, false, false, false, false, false);
                }
            }
        }
        else if (Tab == VhrTab::Routes)
        {
            if (B == 0) MenuKeys(Tab, bShift, false, false, false, false, true, false, false, false);
            if (B == 1) MenuKeys(Tab, bShift, false, false, false, false, false, false, true, false);
            if (B == 2)
            {
                if (WasPending != 2)
                    PendingBtn = 2;
                else
                    MenuKeys(Tab, bShift, false, false, false, false, false, true, false, false);
            }
            if (B == 3) MenuKeys(Tab, bShift, false, false, false, false, false, false, false, true);
            if (B == 4) MenuKeys(Tab, bShift, false, false, true, false, false, false, false, false);
            if (B == 5) MenuKeys(Tab, bShift, false, false, false, true, false, false, false, false);
        }
    }

    void MenuMouse()
    {
        APlayerController PC = Gameplay::GetPlayerController(0);
        if (PC == nullptr || Menu == nullptr)
            return;
        bool bShift = PC.IsInputKeyDown(EKeys::LeftShift) || PC.IsInputKeyDown(EKeys::RightShift);
        FVector2D L = MenuLocal();
        int Hover = ButtonAt(L);
        Menu.HoverButtons(Hover, InClose(L));
        bool bClick = PollKey(PC, EKeys::LeftMouseButton, 18, false);

        int Wheel = WheelDir(PC);
        if (Wheel != 0)
        {
            if (Tab == VhrTab::Map && L.X < VHR_RIGHT_X - 30)
                MenuKeys(Tab, bShift, false, false, Wheel < 0, Wheel > 0, false, false, false, false);
            else
                MenuKeys(Tab, bShift, Wheel < 0, Wheel > 0, false, false, false, false, false, false);
        }
        if (Tab == VhrTab::All && View == 0)
        {
            int HRow = Math::FloorToInt((L.Y - VHR_ROW_Y) / VHR_ROW_H);
            int NewKey = -1;
            if (HRow >= 0 && HRow < VHR_ROWS)
            {
                if (L.X >= 28 && L.X < 330)
                    NewKey = 100 + HRow;
                else if (L.X >= 345 && L.X < 1060)
                    NewKey = 200 + HRow;
            }
            if (NewKey != HoverKey)
            {
                HoverKey = NewKey;
                RefreshMenu();
            }
        }
        if (!bClick)
            return;
        int WasPending = PendingBtn;
        PendingBtn = -1;
        if (InClose(L))
        {
            SetMenu(false);
            return;
        }
        if (bTT && Hover < 0)
            return;
        // Tabs.
        if (L.Y >= 76 && L.Y <= 110)
        {
            for (int i = 0; i < TabCount(); i++)
            {
                if (L.X >= 30 + i * 230 && L.X < 30 + i * 230 + 220)
                {
                    View = 0;
                    bReplay = false;
                    bPickCompare = false;
                    MenuKeys(i, false, false, false, false, false, false, false, false, false);
                    RefreshMenu();
                    return;
                }
            }
        }
        if (Hover >= 0)
        {
            ClickButton(Hover, WasPending, bShift);
            RefreshMenu();
            return;
        }
        int Row = Math::FloorToInt((L.Y - VHR_ROW_Y) / VHR_ROW_H);
        bool bLeftCol = L.X >= 28 && L.X < VHR_RIGHT_X - 30;
        bool bRightCol = L.X >= VHR_RIGHT_X - 10 && L.X <= VHR_MENU_W - 20;
        int A = Data.Active;
        if (Tab == VhrTab::Map && bLeftCol && L.Y >= 132 && L.Y <= 772)
        {
            ClickMap(L.X - 28, L.Y - 132);
            RefreshMenu();
            return;
        }
        if (Row < 0 || Row >= VHR_ROWS)
        {
            RefreshMenu();
            return;
        }
        if (View != 0)
        {
            ViewClick(L.X, Row);
            RefreshMenu();
            return;
        }
        if (Tab == VhrTab::All)
        {
            if (L.X >= 28 && L.X < 330)
                AllLeftClick(Row);
            else if (L.X >= 345 && L.X < 1060 && Row >= 2)
            {
                int Count = FilteredRuns().Num();
                int Rows = VHR_ROWS - 2;
                int First = Math::Max(0, Math::Min(SelRun - (Rows >> 1), Count - Rows));
                if (First + Row - 2 < Count)
                {
                    SelRun = First + Row - 2;
                    bReplay = false;
                    if (bPickCompare)
                        PickRun();
                }
            }
            else if (L.X >= 1075 && L.X <= 1660 && Row >= 3 && Row < 3 + Data.Routes[A].Gates.Num() + 1 && Row <= 12)
            {
                SelSection = Row - 3;
                bReplay = false;
            }
        }
        else if (Tab == VhrTab::Runs && bLeftCol)
        {
            int Count = FilteredRuns().Num();
            int Rows = VHR_ROWS - 1;
            int First = Math::Max(0, Math::Min(SelRun - (Rows >> 1), Count - Rows));
            if (Row >= 1 && First + Row - 1 < Count)
            {
                SelRun = First + Row - 1;
                if (bPickCompare)
                    PickRun();
            }
        }
        else if (Tab == VhrTab::Runs && bRightCol && Row >= 3 && Row < 3 + Data.Routes[A].Gates.Num() + 1)
        {
            SelSection = Row - 3;
            bReplay = false;
        }
        else if (Tab == VhrTab::Map && bRightCol)
        {
            int G = Row - 3;
            if (G >= 0 && G < Data.Routes[A].Gates.Num())
                SelGate = G;
            else if (MapRouteRow >= 0 && Row >= MapRouteRow && Row - MapRouteRow < Data.Routes.Num())
                ActivateRoute(Row - MapRouteRow);
        }
        else if (Tab == VhrTab::Routes && bLeftCol)
        {
            if (Row < Data.Routes.Num())
                SelRoute = Row;
        }
        else if (Tab == VhrTab::Settings && bLeftCol)
        {
            TArray<int> Ids = SettingIds();
            int RowK = Row - 1 + SettingScroll;
            if (Row >= 1 && RowK < Ids.Num())
            {
                SelSetting = RowK;
                if (Ids[RowK] == 7)
                    MenuKeys(Tab, false, false, false, false, false, false, true, false, false);
                else
                {
                    bConfirmWipe = false;
                    ChangeSetting(Ids[RowK], 1);
                }
            }
        }
        RefreshMenu();
    }

    // Click on the MAP page's map: move the cursor to the nearest point of the reference path.
    float64 MenuMapOffX = 0;
    float64 MenuMapOffY = 0;
    float64 MenuMapScale = 1;
    void ClickMap(float64 X, float64 Y)
    {
        int Ref = RefRunIndex(Data.Active);
        if (Ref < 0)
            return;
        float64 BestD = 1.0e18;
        int Best = Cursor;
        for (int i = 0; i < Data.Runs[Ref].Points.Num(); i++)
        {
            FVector P = Data.Runs[Ref].Points[i];
            float64 DX = MenuMapOffX + P.Y * MenuMapScale - X;
            float64 DY = MenuMapOffY - P.X * MenuMapScale - Y;
            float64 D = DX * DX + DY * DY;
            if (D < BestD)
            {
                BestD = D;
                Best = i;
            }
        }
        Cursor = Best;
    }

    void HandleKeys()
    {
        APlayerController PC = Gameplay::GetPlayerController(0);
        if (PC == nullptr)
            return;
        bool bShift = PC.IsInputKeyDown(EKeys::LeftShift) || PC.IsInputKeyDown(EKeys::RightShift);
        if (CornerSaveAt > 0 && Gameplay::GetRealTimeSeconds() >= CornerSaveAt)
        {
            CornerSaveAt = -1;
            Settings.FeedMode = FeedMode;
            Settings.MiniZoom = MiniZoom;
            Settings.FeedBase = FeedBase;
            Settings.FeedSpin = FeedSpin;
            SaveSettings();
        }
        if (ListenForKey(PC))
            return;
        // During play only the menu key (F6 by default) is read. Everything else is read only while the menu is open.
        bool kF6 = PollKey(PC, KeyOf(Settings.KeyMenu), 0, false);
        bool kF7 = PollKey(PC, KeyOf(Settings.KeyTrial), 21, false);
        bool kCorner = PollKey(PC, KeyOf(Settings.KeyCorner), 37, false);
        if (kCorner && bShift)
        {
            FeedMode = FeedMode >= 3 ? 0 : FeedMode + 1;
            CornerChanged();
            FString CK = KeyName(Settings.KeyCorner);
            if (FeedMode == 0) Flash("Minimap   Up/Down zoom");
            if (FeedMode == 1) Flash("Chase cam (keeps out of walls)   Up/Down zoom   Left/Right spin");
            if (FeedMode == 2) Flash("Chase cam (no clip)   Up/Down zoom   Left/Right spin");
            if (FeedMode == 3) Flash(f"Corner view off   Shift+{CK} brings it back");
            return;
        }
        if (!bMenuOpen && !bWatching && FeedMode != 3)
            CornerKeys(PC);
        if (kF7)
        {
            ToggleTrial();
            return;
        }
        if (!bMenuOpen)
        {
            if (kF6)
            {
                SetMenu(true);
                bPrimeKeys = true;
            }
            return;
        }
        bool kBack = PollKey(PC, EKeys::BackSpace, 1, false);
        bool k1 = PollKey(PC, EKeys::One, 2, false);
        bool k2 = PollKey(PC, EKeys::Two, 3, false);
        bool k3 = PollKey(PC, EKeys::Three, 4, false);
        bool k4 = PollKey(PC, EKeys::Four, 5, false);
        bool k5 = PollKey(PC, EKeys::Five, 6, false);
        bool kTab = PollKey(PC, EKeys::Tab, 7, false);
        bool kPgUp = PollKey(PC, EKeys::PageUp, 8, false);
        bool kPgDn = PollKey(PC, EKeys::PageDown, 9, false);
        bool kUp = PollKey(PC, EKeys::Up, 10, true);
        bool kDown = PollKey(PC, EKeys::Down, 11, true);
        bool kLeft = PollKey(PC, EKeys::Left, 12, true);
        bool kRight = PollKey(PC, EKeys::Right, 13, true);
        bool kEnter = PollKey(PC, EKeys::Enter, 14, false);
        bool kDel = PollKey(PC, EKeys::Delete, 15, false);
        bool kIns = PollKey(PC, EKeys::Insert, 16, false);
        bool kHome = PollKey(PC, EKeys::Home, 17, false);
        bool kEsc = PollKey(PC, EKeys::Escape, 19, false);
        bool k6 = PollKey(PC, EKeys::Six, 22, false);
        bool kC = PollKey(PC, EKeys::C, 23, false);
        bool kP = PollKey(PC, EKeys::P, 24, false);
        bool kF = PollKey(PC, EKeys::F, 25, false);
        bool kS = PollKey(PC, EKeys::S, 31, false);
        bool kN = PollKey(PC, EKeys::N, 32, false);
        if (bPrimeKeys)
        {
            // First menu frame: keys still held from play must not act.
            bPrimeKeys = false;
            PollKey(PC, EKeys::LeftMouseButton, 18, false);
            return;
        }
        if (bNoteEdit && bMenuOpen)
        {
            NoteKeys(PC, kEnter, kEsc, kBack);
            return;
        }
        if (kEsc)
        {
            // Esc opens the game's own pause menu; let it take over the pause and close ours.
            HandMenuToGame();
            return;
        }
        if (kBack && (View != 0 || bPickCompare))
        {
            CloseView();
            RefreshMenu();
            return;
        }
        if (kF6 || kBack)
        {
            SetMenu(!bMenuOpen);
            return;
        }
        if (bMenuOpen)
        {
            if (bTT)
            {
                // Time trial panel: 1-6 are its buttons.
                if (k1) TrialButton(0);
                if (k2) TrialButton(1);
                if (k3) TrialButton(2);
                if (k4) TrialButton(3);
                if (k5) TrialButton(4);
                if (k6) TrialButton(5);
                return;
            }
            if (View != 0)
            {
                if (kLeft || kRight)
                {
                    int SecN = Data.Routes[Data.Active].Gates.Num() + 1;
                    SelSection = Math::Max(0, Math::Min(SecN - 1, SelSection + (kRight ? 1 : -1)));
                    if (View == 2)
                    {
                        bReplay = false;
                        ToggleReplay();
                    }
                }
                if (kEnter)
                    ViewButton(View == 3 ? 0 : (View == 1 ? 0 : 0));
                if (kP && View == 2)
                    ViewButton(0);
                RefreshMenu();
                return;
            }
            if (kC && IsRunsTab())
            {
                ClickCompare();
                RefreshMenu();
                return;
            }
            if (kS && IsRunsTab())
            {
                SortMode = (SortMode + 1) % 3;
                SelRun = 0;
                RefreshMenu();
                return;
            }
            if (kN && IsRunsTab())
            {
                StartNote();
                return;
            }
            if (kF && IsRunsTab())
            {
                SetFilter((RunFilter + 1) % 3);
                RefreshMenu();
                return;
            }
            if (kP)
            {
                ToggleReplay();
                RefreshMenu();
                return;
            }
            int NewTab = Tab;
            if (k1) NewTab = VhrTab::Runs;
            if (k2) NewTab = VhrTab::Map;
            if (k3) NewTab = VhrTab::Stats;
            if (k4) NewTab = VhrTab::Settings;
            if (k5 && Settings.Layout == 1) NewTab = VhrTab::All;
            bMapRoute = false;
            bMapNew = false;
            bMapDelRoute = false;
            bMapRecut = false;
            bMapSizeDn = false;
            bMapSizeUp = false;
            if (Tab == VhrTab::Map)
            {
                bMapRoute = PollKey(PC, EKeys::R, 26, false);
                bMapNew = PollKey(PC, EKeys::N, 27, false);
                bMapRecut = PollKey(PC, EKeys::A, 28, false);
                bMapSizeDn = PollKey(PC, EKeys::LeftBracket, 29, true);
                bMapSizeUp = PollKey(PC, EKeys::RightBracket, 30, true);
            }
            if (kPgDn || kTab) NewTab = (Tab + 1) % TabCount();
            if (kPgUp) NewTab = (Tab + TabCount() - 1) % TabCount();
            MenuKeys(NewTab, bShift, kUp, kDown, kLeft, kRight, kEnter, kDel, kIns, kHome);
            return;
        }
    }

    void MenuKeys(int NewTab, bool bShift, bool bUp, bool bDown, bool bLeft, bool bRight, bool bEnter, bool bDel, bool bIns, bool bHome)
    {
        int Step = bShift ? 10 : 1;
        bool bChanged = NewTab != Tab;
        Tab = NewTab;
        if (bUp || bDown || bLeft || bRight || bEnter || bDel || bIns || bHome)
            bChanged = true;
        if (bMapRoute || bMapNew || bMapDelRoute || bMapRecut || bMapSizeDn || bMapSizeUp)
            bChanged = true;
        if (!bChanged)
            return;
        if (!bDel)
            bConfirmWipe = false;

        int A = Data.Active;
        if (IsRunsTab())
        {
            int Count = FilteredRuns().Num();
            if (bUp) SelRun = Math::Max(0, SelRun - Step);
            if (bDown) SelRun = Math::Min(Math::Max(Count - 1, 0), SelRun + Step);
            int Idx = SelectedRunIndex();
            int SecCount = Data.Routes[A].Gates.Num() + 1;
            if (bLeft) SelSection = Math::Max(0, SelSection - 1);
            if (bRight) SelSection = Math::Min(SecCount - 1, SelSection + 1);
            if (bUp || bDown)
                bReplay = false;
            if ((bLeft || bRight) && bReplay)
            {
                bReplay = false;
            }
            if (bEnter && Idx >= 0 && bPickCompare)
                PickRun();
            else if (bEnter && Idx >= 0)
                UseAsReference(Idx);
            if (bDel && Idx >= 0)
                DeleteRun(Idx);
        }
        else if (Tab == VhrTab::Stats)
        {
            if (bUp) StatScroll = Math::Max(0, StatScroll - 1);
            if (bDown) StatScroll = StatScroll + 1;
            if (bLeft) SecScroll = Math::Max(0, SecScroll - 1);
            if (bRight) SecScroll = SecScroll + 1;
        }
        else if (Tab == VhrTab::Map)
        {
            int Ref = RefRunIndex(A);
            int Len = Ref >= 0 ? Data.Runs[Ref].Points.Num() : 0;
            if (bLeft) Cursor = Math::Max(0, Cursor - Step);
            if (bRight) Cursor = Math::Min(Math::Max(Len - 1, 0), Cursor + Step);
            int Gates = Data.Routes[A].Gates.Num();
            if (bUp) SelGate = Math::Max(0, SelGate - 1);
            if (bDown) SelGate = Math::Min(Math::Max(Gates - 1, 0), SelGate + 1);
            if (bEnter && Ref >= 0 && Len > 0)
            {
                SelGate = InsertGate(A, Data.Runs[Ref].Points[Cursor]);
                GatesChanged(f"Checkpoint added");
            }
            if (bDel && Gates > 0)
                RemoveGate(SelGate);
            if (bIns && Ref >= 0 && Len > 0 && Gates > 0)
            {
                Data.Routes[A].Gates.RemoveAt(SelGate);
                SelGate = InsertGate(A, Data.Runs[Ref].Points[Cursor]);
                GatesChanged("Checkpoint moved");
            }
            if (bHome && Gates > 0 && Ref >= 0)
                Cursor = Progress(Ref, Data.Routes[A].Gates[SelGate]);
            // Route controls (the old ROUTES tab lives here now).
            if (bMapRoute)
                ActivateRoute((Data.Active + 1) % Data.Routes.Num());
            if (bMapNew)
                NewRoute();
            if (bMapDelRoute)
                DeleteRoute(SelRoute);
            if (bMapRecut)
                ResetRouteToAuto(Data.Active);
            if (bMapSizeDn || bMapSizeUp)
            {
                float64 Rad = Data.Routes[Data.Active].GateRadius;
                Rad = bMapSizeUp ? Math::Min(Rad + 50.0, 1500.0) : Math::Max(Rad - 50.0, 100.0);
                Data.Routes[Data.Active].GateRadius = float32(Rad);
                Retime(Data.Active);
                SaveData();
                RebuildMarkers();
            }
            bMapRoute = false;
            bMapNew = false;
            bMapDelRoute = false;
            bMapRecut = false;
            bMapSizeDn = false;
            bMapSizeUp = false;
        }
        else if (Tab == VhrTab::Routes)
        {
            if (bUp) SelRoute = Math::Max(0, SelRoute - 1);
            if (bDown) SelRoute = Math::Min(Data.Routes.Num() - 1, SelRoute + 1);
            if (bEnter) ActivateRoute(SelRoute);
            if (bIns) NewRoute();
            if (bDel) DeleteRoute(SelRoute);
            if (bHome) ResetRouteToAuto(SelRoute);
            if (bLeft || bRight)
            {
                float64 Rad = Data.Routes[SelRoute].GateRadius;
                Rad = bRight ? Math::Min(Rad + 50.0, 1500.0) : Math::Max(Rad - 50.0, 100.0);
                Data.Routes[SelRoute].GateRadius = float32(Rad);
                Retime(SelRoute);
                SaveData();
                RebuildMarkers();
            }
        }
        else if (Tab == VhrTab::Settings)
        {
            TArray<int> Ids = SettingIds();
            if (bUp) SelSetting = Math::Max(0, SelSetting - 1);
            if (bDown) SelSetting = Math::Min(Ids.Num() - 1, SelSetting + 1);
            SelSetting = Math::Max(0, Math::Min(SelSetting, Ids.Num() - 1));
            if ((bEnter || bLeft || bRight) && Ids[SelSetting] != 7)
                ChangeSetting(Ids[SelSetting], bLeft ? -1 : 1);
            if (bDel && Ids[SelSetting] == 7)
            {
                if (bConfirmWipe)
                {
                    TArray<int> Gone;
                    for (int d = 0; d < Data.Runs.Num(); d++)
                        Gone.Add(Data.Runs[d].Id);
                    Data.Runs.Empty();
                    for (int g = 0; g < Gone.Num(); g++)
                        DeleteRunGhost(Gone[g]);
                    Data.TotalAttempts = 0;
                    Data.TotalResets = 0;
                    for (int r = 0; r < Data.Routes.Num(); r++)
                        Retime(r);
                    SaveData();
                    Flash("All runs on this map deleted");
                    bConfirmWipe = false;
                }
                else
                    bConfirmWipe = true;
            }
        }
        RefreshMenu();
    }

    // =========================================================================== actions

    void Flash(FString Text)
    {
        Notice = Text;
        NoticeUntil = System::GetGameTimeInSeconds() + 3.0;
    }

    void GatesChanged(FString Why)
    {
        int A = Data.Active;
        Data.Routes[A].LayoutVersion++;      // new layout: old golds/PB no longer apply
        Retime(A);
        SaveData();
        RebuildMarkers();
        int N = Data.Routes[A].Gates.Num();
        Flash(f"{Why} - {N} checkpoints (layout v{Data.Routes[A].LayoutVersion})");
        if (bMenuOpen)
            RefreshMenu();
    }

    void PlaceGateHere()
    {
        APawn Pawn = Gameplay::GetPlayerPawn(0);
        if (Pawn == nullptr)
            return;
        int A = Data.Active;
        if (Data.Routes[A].bAuto && Data.Routes[A].Gates.Num() > 0)
            Data.Routes[A].Gates.Empty();       // switching an auto route to your own checkpoints
        int At = InsertGate(A, Pawn.GetActorLocation());
        int Shown = At + 1;
        GatesChanged(f"Checkpoint {Shown} placed");
    }

    void RemoveGate(int G)
    {
        int A = Data.Active;
        if (G < 0 || G >= Data.Routes[A].Gates.Num())
            return;
        Data.Routes[A].Gates.RemoveAt(G);
        Data.Routes[A].bAuto = false;
        if (Data.Routes[A].Gates.Num() == 0)
            Data.Routes[A].bAuto = true;
        SelGate = Math::Max(0, Math::Min(SelGate, Data.Routes[A].Gates.Num() - 1));
        GatesChanged("Checkpoint removed");
    }

    void UseAsReference(int RunIdx)
    {
        if (RunIdx < 0 || Data.Runs[RunIdx].Outcome != "Completed" || Data.Runs[RunIdx].Points.Num() < 2)
        {
            Flash("Pick a completed run that still has its path");
            return;
        }
        int A = Data.Active;
        int Id = Data.Runs[RunIdx].Id;
        if (Data.Routes[A].bAuto)
            CutAutoGates(A, RunIdx);
        else
            Data.Routes[A].RefRunId = Id;
        Cursor = 0;
        GatesChanged(f"Run #{Id} is the reference");
    }

    void DeleteRun(int RunIdx)
    {
        int Id = Data.Runs[RunIdx].Id;
        Data.Runs.RemoveAt(RunIdx);
        for (int r = 0; r < Data.Routes.Num(); r++)
        {
            if (Data.Routes[r].RefRunId == Id)
                Data.Routes[r].RefRunId = -1;
            Retime(r);
        }
        DeleteRunGhost(Id);
        SelRun = Math::Max(0, Math::Min(SelRun, Data.Runs.Num() - 1));
        SaveData();
        Flash(f"Run #{Id} deleted");
    }

    void ActivateRoute(int R)
    {
        if (R < 0 || R >= Data.Routes.Num())
            return;
        Data.Active = R;
        SelRoute = R;
        SelGate = 0;
        Cursor = 0;
        bInAttempt = false;
        Retime(R);
        SaveData();
        RebuildMarkers();
        FString N = Data.Routes[R].Name;
        Flash(f"Route: {N}");
    }

    int CmpIndex()
    {
        for (int i = 0; i < Data.Runs.Num(); i++)
        {
            if (Data.Runs[i].Id == CmpRunId)
                return i;
        }
        return -1;
    }

    void ToggleCompare()
    {
        int Idx = SelectedRunIndex();
        if (Idx < 0)
            return;
        int Id = Data.Runs[Idx].Id;
        if (CmpRunId == Id)
        {
            CmpRunId = -1;
            Flash("Comparison cleared");
        }
        else
        {
            CmpRunId = Id;
            Flash(f"Run #{Id} marked - other runs now compare against it");
        }
        bReplay = false;
    }

    FVector PosAt(int RunIdx, float64 T)
    {
        int N = Math::Min(Data.Runs[RunIdx].Points.Num(), Data.Runs[RunIdx].Times.Num());
        if (N == 0)
            return FVector(0, 0, 0);
        if (T <= Data.Runs[RunIdx].Times[0])
            return Data.Runs[RunIdx].Points[0];
        for (int i = 1; i < N; i++)
        {
            if (Data.Runs[RunIdx].Times[i] >= T)
            {
                float64 D = Data.Runs[RunIdx].Times[i] - Data.Runs[RunIdx].Times[i - 1];
                float64 F = D > 0.0001 ? (T - Data.Runs[RunIdx].Times[i - 1]) / D : 1.0;
                return Data.Runs[RunIdx].Points[i - 1] + (Data.Runs[RunIdx].Points[i] - Data.Runs[RunIdx].Points[i - 1]) * F;
            }
        }
        return Data.Runs[RunIdx].Points[N - 1];
    }

    // X = path length (cm) between two times of a run, Y = fastest speed seen, Z = average speed. Zero without a path.
    FVector SectionStats(int RunIdx, float64 T0, float64 T1)
    {
        int N = Math::Min(Data.Runs[RunIdx].Points.Num(), Data.Runs[RunIdx].Times.Num());
        float64 Len = 0;
        float64 Top = 0;
        for (int i = 1; i < N; i++)
        {
            float64 Ti = Data.Runs[RunIdx].Times[i];
            float64 D = Ti - Data.Runs[RunIdx].Times[i - 1];
            if (Ti <= T0 || Ti > T1 || D <= 0.0001)
                continue;
            float64 Step = (Data.Runs[RunIdx].Points[i] - Data.Runs[RunIdx].Points[i - 1]).Size();
            Len += Step;
            Top = Math::Max(Top, Step / D);
        }
        float64 Span = T1 - T0;
        return FVector(Len, Top, Span > 0.0001 ? Len / Span : 0.0);
    }

    float64 SectionStart(int RunIdx, int Sec)
    {
        if (Sec <= 0)
            return 0;
        TArray<float64> S = RunSplits(RunIdx, Data.Active);
        if (Sec - 1 >= S.Num())
            return -1;
        return S[Sec - 1];
    }

    float64 SectionEnd(int RunIdx, int Sec)
    {
        TArray<float64> S = RunSplits(RunIdx, Data.Active);
        if (Sec >= S.Num() || S[Sec] < 0)
            return Data.Runs[RunIdx].Time;
        return S[Sec];
    }

    // The run to race the selected one against: the marked run, else the reference.
    int ReplayOther(int Sel)
    {
        int C = CmpIndex();
        EnsureGhostPath(C);
        if (C >= 0 && C != Sel && Data.Runs[C].Points.Num() > 1)
            return C;
        int R = RefRunIndex(Data.Active);
        if (R >= 0 && R != Sel && Data.Runs[R].Points.Num() > 1)
            return R;
        return -1;
    }

    // Play, pause or restart the replay of the selected run against the marked run (or the reference).
    void ToggleReplay()
    {
        if (bReplay && !bReplayPaused)
        {
            bReplayPaused = true;
            return;
        }
        if (bReplay && bReplayPaused && ReplayT < ReplayLen)
        {
            bReplayPaused = false;
            LastReplayReal = Gameplay::GetRealTimeSeconds();
            return;
        }
        int Sel = View != 0 ? RunIndexById(ViewAId) : SelectedRunIndex();
        EnsureGhostPath(Sel);
        if (Sel < 0 || Data.Runs[Sel].Points.Num() < 2)
        {
            Flash("That run has no stored path (Settings: Keep failed paths)");
            return;
        }
        int Other = View != 0 ? RunIndexById(ViewBId) : ReplayOther(Sel);
        EnsureGhostPath(Other);
        if (Other < 0)
        {
            Flash("Pick a second run to race against");
            return;
        }
        int SecCount = Data.Routes[Data.Active].Gates.Num() + 1;
        SelSection = Math::Max(0, Math::Min(SelSection, SecCount - 1));
        float64 DurA = SectionEnd(Sel, SelSection) - SectionStart(Sel, SelSection);
        float64 DurB = SectionEnd(Other, SelSection) - SectionStart(Other, SelSection);
        ReplayLen = Math::Max(DurA, DurB) + 0.5;
        bReplay = true;
        bReplayPaused = false;
        ReplayT = 0;
        LastReplayReal = Gameplay::GetRealTimeSeconds();
    }

    void ReplaySlower()
    {
        ReplaySpeed = Math::Max(0.125, ReplaySpeed * 0.5);
    }

    void ReplayFaster()
    {
        ReplaySpeed = Math::Min(4.0, ReplaySpeed * 2.0);
    }

    void NewRouteFromRun(int RunIdx)
    {
        if (RunIdx < 0 || Data.Runs[RunIdx].Outcome != "Completed" || Data.Runs[RunIdx].Points.Num() < 2)
        {
            Flash("Select a completed run with a path to build a route from");
            return;
        }
        NewRoute();
        UseAsReference(RunIdx);
    }

    // A name is shown everywhere a route is named, so never hand out one a route or an old run carries
    // (deleting a route leaves its runs behind).
    FString NextRouteName()
    {
        int Number = 1;
        while (true)
        {
            FString Try = f"Route {Number}";
            bool bUsed = false;
            for (int r = 0; r < Data.Routes.Num(); r++)
                if (Data.Routes[r].Name == Try)
                    bUsed = true;
            for (int i = 0; i < Data.Runs.Num(); i++)
                if (Data.Runs[i].Route == Try)
                    bUsed = true;
            if (!bUsed)
                return Try;
            Number++;
        }
        return "Route";
    }

    void NewRoute()
    {
        FVhRoute R;
        R.Id = Data.NextRouteId++;
        FString NewName = NextRouteName();
        R.Name = NewName;
        Data.Routes.Add(R);
        ActivateRoute(Data.Routes.Num() - 1);
        Flash(f"New route: {NewName} - finish once, or add checkpoints on the MAP page");
    }

    void DeleteRoute(int R)
    {
        if (Data.Routes.Num() <= 1 || R < 0 || R >= Data.Routes.Num())
            return;
        Data.Routes.RemoveAt(R);
        ActivateRoute(Math::Min(Data.Active, Data.Routes.Num() - 1));
        SelRoute = Data.Active;
    }

    void ResetRouteToAuto(int R)
    {
        int Ref = RefRunIndex(R);
        if (Ref < 0)
            return;
        CutAutoGates(R, Ref);
        Retime(R);
        SaveData();
        RebuildMarkers();
        Flash("Route re-cut into 10 equal sections");
    }

    void ToggleRadius()
    {
        Settings.bRadius = !Settings.bRadius;
        SaveSettings();
        RebuildMarkers();
        Flash(Settings.bRadius ? "Checkpoint radius shown" : "Checkpoint radius hidden");
    }

    void ToggleMarkers()
    {
        Settings.bMarkers = !Settings.bMarkers;
        SaveSettings();
        RebuildMarkers();
        Flash(Settings.bMarkers ? "Checkpoint markers shown" : "Checkpoint markers hidden");
    }

    void ChangeSetting(int Which, int Dir)
    {
        if (Which == 0)
        {
            ToggleMarkers();
            return;
        }
        if (Which == 1)
            Settings.bNumbers = !Settings.bNumbers;
        if (Which == 2)
            Settings.bHud = !Settings.bHud;
        if (Which == 3)
            Settings.Theme = (Settings.Theme + VhrTheme::Count + Dir) % VhrTheme::Count;
        if (Which == 4)
            Settings.bMiniMap = !Settings.bMiniMap;
        if (Which == 5)
        {
            ToggleRadius();
            return;
        }
        if (Which == 6)
            Settings.bMiniFit = !Settings.bMiniFit;
        if (Which == 20) Settings.bHudDelta = !Settings.bHudDelta;
        if (Which == 21) Settings.bHudRoute = !Settings.bHudRoute;
        if (Which == 22) Settings.bHudCp = !Settings.bHudCp;
        if (Which == 23) Settings.bHudPb = !Settings.bHudPb;
        if (Which == 24) Settings.bHudSob = !Settings.bHudSob;
        if (Which == 25) Settings.bHudSobRuns = !Settings.bHudSobRuns;
        if (Which == 26) Settings.bHudBpt = !Settings.bHudBpt;
        if (Which == 27) Settings.bHudNotice = !Settings.bHudNotice;
        if (Which == 29)
        {
            Settings.bHudBoard = !Settings.bHudBoard;
            if (Settings.bHudBoard && !bBoardRead)
                BoardRequest();
        }
        if (Which == 28) Settings.AttemptMode = (Settings.AttemptMode + 3 + (Dir < 0 ? -1 : 1)) % 3;
        if (Which == 8) Settings.bKeepFailed = !Settings.bKeepFailed;
        if (Which == 13)
        {
            Settings.CompareMode = (Settings.CompareMode + 3 + (Dir < 0 ? -1 : 1)) % 3;
            FString CN = RefName();
            Flash(f"Comparing with: {CN}");
        }
        if (Which == 12)
        {
            Settings.TrackMode = (Settings.TrackMode + 3 + (Dir < 0 ? -1 : 1)) % 3;
            if (Settings.TrackMode == 0) Flash("Run tracking: every run is kept");
            if (Settings.TrackMode == 1) Flash("Run tracking: finished runs only (resets are only counted)");
            if (Settings.TrackMode == 2) Flash("Run tracking: PB only (other runs are only counted)");
        }
        if (Which == 14)
        {
            Settings.HistoryKeep = Math::Max(VHR_HISTORY_MIN, Math::Min(VHR_HISTORY_MAX, Settings.HistoryKeep + (Dir < 0 ? -VHR_HISTORY_STEP : VHR_HISTORY_STEP)));
            int K = Settings.HistoryKeep;
            Flash(f"History keeps the newest {K} lines");
        }
        if (Which >= 30 && Which <= 35)
        {
            StartListen(Which);
            return;
        }
        if (Which == 9) Settings.Look = (Settings.Look + (Dir < 0 ? 4 : 1)) % 5;
        if (Which == 10)
        {
            Settings.Layout = Settings.Layout == 1 ? 0 : 1;
            if (Settings.Layout == 0 && Tab == VhrTab::All)
                Tab = VhrTab::Runs;
        }
        SaveSettings();
        RebuildMarkers();
    }

    // =========================================================================== markers

    void RebuildMarkers()
    {
        for (int i = 0; i < Markers.Num(); i++)
        {
            if (Markers[i] != nullptr)
                Markers[i].DestroyActor();
        }
        Markers.Empty();
        for (int i = 0; i < RingDots.Num(); i++)
        {
            if (RingDots[i] != nullptr)
                RingDots[i].DestroyActor();
        }
        RingDots.Empty();
        RingDotGate.Empty();
        if (bTT)
        {
            TrialBuildMarkers();
            return;
        }
        if (Settings == nullptr || CylinderMesh == nullptr || Data == nullptr)
            return;
        int A = Data.Active;
        float64 Rad = Data.Routes[A].GateRadius;
        for (int i = 0; i < Data.Routes[A].Gates.Num(); i++)
        {
            FVector G = Data.Routes[A].Gates[i];
            if (Settings.bMarkers)
            {
                AVhGateMarker M = Cast<AVhGateMarker>(SpawnActor(AVhGateMarker::StaticClass(), G, FRotator::ZeroRotator));
                if (M != nullptr)
                {
                    M.Setup(CylinderMesh, SphereMesh, ShapeMaterial, i + 1, Settings.bNumbers, Data.Routes[A].GateRadius);
                    Markers.Add(M);
                }
            }
            // The trigger radius: a ring of small dots on the sphere's edge at checkpoint height.
            if (Settings.bRadius && SphereMesh != nullptr)
            {
                for (int d = 0; d < VHR_RING_DOTS; d++)
                {
                    float64 Ang = 6.283185307 * d / VHR_RING_DOTS;
                    FVector P = G + FVector(Math::Cos(Ang) * Rad, Math::Sin(Ang) * Rad, 0);
                    AVhRadiusDot Dot = Cast<AVhRadiusDot>(SpawnActor(AVhRadiusDot::StaticClass(), P, FRotator::ZeroRotator));
                    if (Dot == nullptr)
                        continue;
                    Dot.Setup(SphereMesh, ShapeMaterial);
                    RingDots.Add(Dot);
                    RingDotGate.Add(i);
                }
            }
        }
        ColourMarkers();
    }

    void ColourMarkers()
    {
        if (bTT)
        {
            TrialColour();
            return;
        }
        FLinearColor Accent = VhrTheme::Accent(Settings.Theme);
        for (int i = 0; i < Markers.Num(); i++)
        {
            if (Markers[i] == nullptr)
                continue;
            FLinearColor C = FLinearColor(0.85, 0.85, 0.85, 1);
            if (GateMissed(i))
                C = VhrRed();
            else if (bInAttempt && i < NextGate)
                C = VhrGreen();
            else if (i == NextGate)
                C = Accent;
            Markers[i].SetColour(C);
        }
        for (int d = 0; d < RingDots.Num(); d++)
        {
            if (RingDots[d] == nullptr)
                continue;
            int g = RingDotGate[d];
            FLinearColor C = FLinearColor(0.3, 0.85, 1.0, 1);
            if (GateMissed(g))
                C = VhrRed();
            else if (bInAttempt && g < NextGate)
                C = VhrGreen();
            else if (g == NextGate)
                C = Accent;
            RingDots[d].SetColour(C);
        }
    }

    // A checkpoint this attempt has passed without hitting (a later one was hit instead).
    bool GateMissed(int g)
    {
        return bInAttempt && g < NextGate && g < GateTimes.Num() && GateTimes[g] < 0;
    }

    void FaceMarkers()
    {
        float64 Now = System::GetGameTimeInSeconds();
        if (Now < NextFace || Markers.Num() == 0)
            return;
        NextFace = Now + 0.05;
        APlayerController PC = Gameplay::GetPlayerController(0);
        if (PC == nullptr || PC.PlayerCameraManager == nullptr)
            return;
        FVector Cam = PC.PlayerCameraManager.GetCameraLocation();
        for (int i = 0; i < Markers.Num(); i++)
        {
            if (Markers[i] != nullptr)
                Markers[i].FaceCamera(Cam);
        }
    }

    // =========================================================================== minimap

    void UpdateMini(APawn Pawn)
    {
        float64 Now = Gameplay::GetRealTimeSeconds();
        if (Now < NextMini)
            return;
        NextMini = Now + 0.05;
        bool bShow = Settings.bMiniMap && Pawn != nullptr;
        if (!bShow)
        {
            if (Mini != nullptr)
                Mini.SetVisibility(ESlateVisibility::Collapsed);
            return;
        }
        if (Mini == nullptr)
        {
            Mini = Cast<UVhMiniMap>(WidgetBlueprint::CreateWidget(TSubclassOf<UUserWidget>(UVhMiniMap::StaticClass()), Gameplay::GetPlayerController(0)));
            if (Mini == nullptr)
                return;
            Mini.BuildMini();
            Mini.AddToViewport(200);
        }
        Mini.SetVisibility(ESlateVisibility::HitTestInvisible);
        FLinearColor Accent = VhrTheme::Accent(Settings.Theme);
        Mini.SetAccent(Accent);

        // Follow mode: player-centred, north up, about 50 m across.
        // Fit mode (setting): north up, zoomed out so the whole route (reference path + checkpoints) fits.
        float64 Half = VHR_MINI * 0.5;
        int A = Data.Active;
        int Ref = RefRunIndex(A);
        MapC = Pawn.GetActorLocation();
        MapScale = VHR_MINI / (5000.0 * MiniZoom);
        bool bFit = false;
        if (Settings.bMiniFit)
        {
            bool bAny = false;
            FVector Lo = FVector(0, 0, 0);
            FVector Hi = FVector(0, 0, 0);
            if (Ref >= 0)
            {
                for (int i = 0; i < Data.Runs[Ref].Points.Num(); i++)
                {
                    FVector P = Data.Runs[Ref].Points[i];
                    if (!bAny) { Lo = P; Hi = P; bAny = true; }
                    Lo = FVector(Math::Min(Lo.X, P.X), Math::Min(Lo.Y, P.Y), 0);
                    Hi = FVector(Math::Max(Hi.X, P.X), Math::Max(Hi.Y, P.Y), 0);
                }
            }
            for (int g = 0; g < Data.Routes[A].Gates.Num(); g++)
            {
                FVector P = Data.Routes[A].Gates[g];
                if (!bAny) { Lo = P; Hi = P; bAny = true; }
                Lo = FVector(Math::Min(Lo.X, P.X), Math::Min(Lo.Y, P.Y), 0);
                Hi = FVector(Math::Max(Hi.X, P.X), Math::Max(Hi.Y, P.Y), 0);
            }
            if (bAny)
            {
                float64 Span = Math::Max(Math::Max(Hi.X - Lo.X, Hi.Y - Lo.Y), 2000.0);
                MapC = FVector((Lo.X + Hi.X) * 0.5, (Lo.Y + Hi.Y) * 0.5, 0);
                MapScale = (VHR_MINI - 40.0) / Span;
                bFit = true;
            }
        }
        Mini.BeginMap();
        if (Ref >= 0)
        {
            int N = Data.Runs[Ref].Points.Num();
            int Step = 1;
            while (N > Step * 250)
                Step++;
            for (int i = 0; i < N; i += Step)
            {
                FVector P = Data.Runs[Ref].Points[i];
                float64 X = MapX(P);
                float64 Y = MapY(P);
                if (X > -4 && X < VHR_MINI + 4 && Y > -4 && Y < VHR_MINI + 4)
                    Mini.Dot(X, Y, 4, FLinearColor(0.85, 0.85, 0.88, 0.55), false);
            }
        }
        {
            int N = Trail.Num();
            int Step = 1;
            if (bFit)
            {
                while (N > Step * 200)
                    Step++;
            }
            for (int i = 0; i < N; i += Step)
            {
                FVector P = Trail[i];
                float64 X = MapX(P);
                float64 Y = MapY(P);
                if (X > -4 && X < VHR_MINI + 4 && Y > -4 && Y < VHR_MINI + 4)
                    Mini.Dot(X, Y, 3, FLinearColor(Accent.R, Accent.G, Accent.B, 0.75), false);
            }
        }
        for (int g = 0; g < Data.Routes[A].Gates.Num(); g++)
        {
            FVector P = Data.Routes[A].Gates[g];
            float64 X = MapX(P);
            float64 Y = MapY(P);
            FLinearColor GC = GateMissed(g) ? VhrRed() : ((bInAttempt && g < NextGate) ? VhrGreen() : (g == NextGate ? Accent : FLinearColor(0.3, 0.85, 1.0, 1)));
            int No = g + 1;
            float64 Reach = Data.Routes[A].GateRadius * MapScale + 10;
            if (X < -Reach || X > VHR_MINI + Reach || Y < -Reach || Y > VHR_MINI + Reach)
            {
                // Off the map: the next checkpoint is pinned to the edge, pointing the way.
                if (g != NextGate)
                    continue;
                float64 DX = X - Half;
                float64 DY = Y - Half;
                float64 M = Math::Max(Math::Abs(DX), Math::Abs(DY));
                if (M <= 0)
                    continue;
                float64 K = (Half - 12.0) / M;
                float64 EX = Half + DX * K;
                float64 EY = Half + DY * K;
                Mini.Dot(EX, EY, 12, GC, true);
                Mini.Label(EX + (DX > 0 ? -22 : 9), EY - 18, f"{No}", 11, GC);
                continue;
            }
            float64 Diameter = Data.Routes[A].GateRadius * 2.0 * MapScale;
            if (Diameter > 6)
                Mini.Ring(X, Y, Diameter, FLinearColor(GC.R, GC.G, GC.B, 0.35));
            Mini.Dot(X, Y, bFit ? 8 : 10, GC, true);
            Mini.Label(X + 8, Y - 18, f"{No}", 11, GC);
        }
        FVector Me = Pawn.GetActorLocation();
        float64 PX = Math::Max(6.0, Math::Min(VHR_MINI - 6.0, MapX(Me)));
        float64 PY = Math::Max(6.0, Math::Min(VHR_MINI - 6.0, MapY(Me)));
        float64 Yaw = Math::DegreesToRadians(Pawn.GetActorRotation().Yaw);
        Mini.Dot(PX + Math::Sin(Yaw) * 11, PY - Math::Cos(Yaw) * 11, 6, Accent, true);
        Mini.Dot(PX, PY, 12, VhrWhite(), true);
        Mini.EndMap();
    }

    FVector MapC;
    float64 MapScale = 1;
    float64 MapX(FVector P) { return VHR_MINI * 0.5 + (P.Y - MapC.Y) * MapScale; }
    float64 MapY(FVector P) { return VHR_MINI * 0.5 - (P.X - MapC.X) * MapScale; }

    // =========================================================================== HUD (under the game timer)

    void UpdateHud()
    {
        CheckHudHost();
        if (DeltaText == nullptr || DeltaText.GetParent() == nullptr)
            AttachHud();
        if (DeltaText == nullptr || InfoText == nullptr)
            return;
        bool bShow = Settings.bHud && !bMenuOpen;
        // GhostView's watch screen already shows the ghost times: keep our lines
        // out of it, and let them come back when the watch ends.
        bool bShowInfo = bShow && !bGvWatching;
        DeltaText.SetVisibility(bShowInfo ? ESlateVisibility::HitTestInvisible : ESlateVisibility::Collapsed);
        InfoText.SetVisibility(bShowInfo ? ESlateVisibility::HitTestInvisible : ESlateVisibility::Collapsed);
        if (!bShowInfo)
            return;
        int A = Data.Active;
        int Sections = Data.Routes[A].Gates.Num() + 1;

        FString Line1 = Settings.bHudDelta ? DeltaLine : "";
        FLinearColor C1 = DeltaColour;
        if (Settings.bHudNotice && System::GetGameTimeInSeconds() < NoticeUntil)
        {
            Line1 = Notice;
            C1 = VhrTheme::Accent(Settings.Theme);
        }
        DeltaText.SetText(FText::FromString(Line1));
        DeltaText.SetColorAndOpacity(FSlateColor(C1));

        FString Info = "";
        int GateCount = Data.Routes[A].Gates.Num();
        if (Settings.bHudRoute)
        {
            Info = Data.Routes[A].Name;
            if (GateCount > 0)
                Info += f"  {Sections} sections";
            else if (Data.Routes[A].bAuto)
                Info += "  - finish a run to place checkpoints";
        }
        if (Settings.bHudCp && GateCount > 0 && NextGate < GateCount)
        {
            APawn Me = Gameplay::GetPlayerPawn(0);
            if (Me != nullptr)
            {
                int Metres = Math::RoundToInt((Data.Routes[A].Gates[NextGate] - Me.GetActorLocation()).Size() / 100.0);
                int NextNo = NextGate + 1;
                Info += f"   CP {NextNo}/{GateCount} {Metres}m";
            }
        }
        if (Settings.bHudPb && Data.Routes[A].PbRunId >= 0)
        {
            FString Pb = TimeText(Data.Routes[A].PbTime);
            Info += f"   PB {Pb}";
        }
        if (Settings.bHudSob)
        {
            float64 Sob = BestToFinish(A, 0, false);
            if (Sob > 0)
            {
                FString SobStr = TimeText(Sob);
                Info += f"   SoB {SobStr}";
            }
        }
        if (Settings.bHudSobRuns)
        {
            float64 SobRuns = BestToFinish(A, 0, true);
            if (SobRuns > 0)
            {
                FString RunsStr = TimeText(SobRuns);
                Info += f"   SoB runs {RunsStr}";
            }
        }
        if (Settings.bHudBpt && bInAttempt)
        {
            // Best possible from here: time at the last point hit + fastest measured way to the finish.
            float64 Rest = BestToFinish(A, LastSplitIndex + 1, false);
            if (Rest >= 0)
            {
                FString Bpt = TimeText(LastSplitTime + Rest);
                Info += f"   BPT {Bpt}";
            }
        }
        if (Settings.bHudBoard && BoardText != "")
            Info += f"   {BoardText}";
        if (Settings.AttemptMode > 0)
        {
            int Att = Settings.AttemptMode == 2 ? SessionAttempts : Data.TotalAttempts;
            int Res = Settings.AttemptMode == 2 ? SessionResets : Data.TotalResets;
            Info += f"   Attempts {Att}  Resets {Res}";
        }
        InfoText.SetText(FText::FromString(Info));
    }

    // GhostView's watch screen widget class, matched by name at runtime so the two mods never depend on each other.
    FString VHR_GV_WATCH_CLASS = "GvScreen";
    // True while a GhostView watch screen is in the viewport. Refreshed with the gameplay UI scan (at most every 0.5 s).
    bool bGvWatching = false;

    UUserWidget FindGameplayUI()
    {
        TArray<UUserWidget> Widgets;
        Widget::GetAllWidgetsOfClass(Widgets, UUserWidget::StaticClass(), false);
        UUserWidget Found = nullptr;
        bGvWatching = false;
        for (int i = 0; i < Widgets.Num(); i++)
        {
            UUserWidget W = Widgets[i];
            if (W == nullptr || !W.IsInViewport())
                continue;
            FString ClassName = W.GetClass().GetName().ToString();
            if (Found == nullptr && ClassName.Contains("GameplayUI"))
                Found = W;
            if (ClassName.Contains(VHR_GV_WATCH_CLASS))
                bGvWatching = true;
        }
        return Found;
    }

    // The game can rebuild or swap its gameplay UI (loading a ghost to chase, for example). Our timer lines live inside it, so when
    // the UI we attached to is replaced (or gone from the screen) forget the old lines and attach to the current one.
    UUserWidget HudHost;
    float64 NextHudCheck = 0;

    void CheckHudHost()
    {
        float64 Now = Gameplay::GetRealTimeSeconds();
        if (Now < NextHudCheck)
            return;
        NextHudCheck = Now + 0.5;
        UUserWidget Cur = FindGameplayUI();
        if (Cur != HudHost)
        {
            HudHost = Cur;
            DeltaText = nullptr;
            InfoText = nullptr;
        }
    }

    void AttachHud()
    {
        UUserWidget Gui = FindGameplayUI();
        if (Gui == nullptr)
            return;
        TArray<UWidget> All;
        Gui.GetAllWidgets(All);
        UTextBlock Timer;
        DeltaText = nullptr;
        InfoText = nullptr;
        for (int i = 0; i < All.Num(); i++)
        {
            UTextBlock T = Cast<UTextBlock>(All[i]);
            if (T == nullptr)
                continue;
            if (T.GetName().ToString() == "TimerText")
                Timer = T;
            if (Math::Abs(T.GetRenderOpacity() - VHR_HUD_MARKER) < 0.0005)
            {
                if (DeltaText == nullptr)
                    DeltaText = T;
                else
                    InfoText = T;
            }
        }
        if (DeltaText != nullptr && InfoText != nullptr)
            return;
        if (Timer == nullptr)
            return;
        UCanvasPanel Canvas = Cast<UCanvasPanel>(Timer.GetParent());
        UCanvasPanelSlot Src = Cast<UCanvasPanelSlot>(Timer.Slot);
        if (Canvas == nullptr || Src == nullptr)
            return;
        DeltaText = MakeHudText(Gui, Canvas, Src, Timer, 0.6, 95);
        InfoText = MakeHudText(Gui, Canvas, Src, Timer, 0.4, 122);
    }

    UTextBlock MakeHudText(UUserWidget Gui, UCanvasPanel Canvas, UCanvasPanelSlot Src, UTextBlock Timer, float32 Scale, float64 Below)
    {
        UTextBlock Text = Cast<UTextBlock>(Gui.ConstructWidget(TSubclassOf<UWidget>(UTextBlock::StaticClass())));
        if (Text == nullptr)
            return nullptr;
        FSlateFontInfo Font = Timer.Font;
        Font.Size = Font.Size * Scale;
        Text.SetFont(Font);
        Text.SetShadowOffset(FVector2D(1, 1));
        Text.SetShadowColorAndOpacity(FLinearColor(0, 0, 0, 0.6));
        Text.SetRenderOpacity(VHR_HUD_MARKER);
        Text.SetVisibility(ESlateVisibility::HitTestInvisible);
        Text.SetText(FText::FromString(""));
        UCanvasPanelSlot Dst = Canvas.AddChildToCanvas(Text);
        if (Dst != nullptr)
        {
            Dst.SetAnchors(Src.GetAnchors());
            Dst.SetAlignment(Src.GetAlignment());
            Dst.SetAutoSize(true);
            Dst.SetPosition(Src.GetPosition() + FVector2D(0, Below));
            Dst.SetZOrder(Src.GetZOrder() + 1);
        }
        return Text;
    }

    // =========================================================================== menu

    bool bWePaused = false;
    bool bWePausedTimer = false;
    bool bWeShowedCursor = false;

    // The game's own pause menu took over (Esc) or the game unpaused itself: close our menu without
    // touching pause, timer or cursor - from here the game's menu owns them.
    bool bSawGamePause = false;

    void HandMenuToGame()
    {
        bSawGamePause = false;
        bWePaused = false;
        bWePausedTimer = false;
        bWeShowedCursor = false;
        bMenuOpen = false;
        PendingBtn = -1;
        bConfirmWipe = false;
        if (Menu != nullptr)
            Menu.SetVisibility(ESlateVisibility::Collapsed);
    }

    void SetMenu(bool bOpen)
    {
        bMenuOpen = bOpen;
        if (bOpen && Menu == nullptr)
        {
            APlayerController PC = Gameplay::GetPlayerController(0);
            Menu = Cast<UVhRouteMenu>(WidgetBlueprint::CreateWidget(TSubclassOf<UUserWidget>(UVhRouteMenu::StaticClass()), PC));
            if (Menu == nullptr)
            {
                bMenuOpen = false;
                return;
            }
            Menu.Build();
            Menu.Owner = this;
            Menu.AddToViewport(60);
        }
        if (bOpen)
        {
            SelRun = 0;
            bReplay = false;
            View = 0;
            bPickCompare = false;
        }
        if (bOpen)
        {
            ImportDownloadedGhosts();
            ImportLocalGhosts();
        }
        if (bOpen && Settings != nullptr && Settings.Layout == 1 && !bOpenedAll)
        {
            Tab = VhrTab::All;
            bOpenedAll = true;
        }
        // World pause + the game's run timer (only if it is running), like Shuffle%. The game's own
        // PauseGameInternal looks more natural but blocks the key/mouse input the menu needs, so it is not used.
        // Closing undoes exactly this. Input mode is never touched.
        UNewVholumeGameInstance GIp = Cast<UNewVholumeGameInstance>(Gameplay::GetGameInstance());
        APlayerController PCp = Gameplay::GetPlayerController(0);
        if (bOpen && !bWePaused && !Gameplay::IsGamePaused())
        {
            Gameplay::SetGamePaused(true);
            bWePaused = true;
            bWePausedTimer = GIp != nullptr && GIp.IsRunClockActive();
            if (bWePausedTimer)
                GIp.PauseTimer();
        }
        else if (!bOpen && bWePaused)
        {
            Gameplay::SetGamePaused(false);
            bWePaused = false;
            if (bWePausedTimer && GIp != nullptr)
                GIp.ResumeTimer();
            bWePausedTimer = false;
        }
        if (PCp != nullptr)
        {
            // Showing the cursor alone leaves the mouse captured by gameplay: the pointer stays frozen
            // until a first click frees it (clicks felt like double clicks). Game+UI mode frees it at once.
            // Only done from normal play (game had no cursor); closing puts plain game input back.
            if (bOpen && !PCp.bShowMouseCursor)
            {
                PCp.bShowMouseCursor = true;
                bWeShowedCursor = true;
                Widget::SetInputMode_GameAndUIEx(PCp);
            }
            else if (!bOpen && bWeShowedCursor)
            {
                PCp.bShowMouseCursor = false;
                bWeShowedCursor = false;
                Widget::SetInputMode_GameOnly(PCp);
            }
        }
        bSawGamePause = false;
        if (!bOpen)
        {
            PendingBtn = -1;
            bConfirmWipe = false;
        }
        if (Menu != nullptr)
            Menu.SetVisibility(bOpen ? ESlateVisibility::HitTestInvisible : ESlateVisibility::Collapsed);
        if (bOpen)
        {
            SelRoute = Data.Active;
            RefreshMenu();
        }
    }

    // Indices into Data.Runs, newest first, for the current filter.
    TArray<int> FilteredRuns()
    {
        TArray<int> R;
        FString Today = FDateTime::UtcNow().ToString().LeftChop(8);
        int Limit = TimeFilter == 2 ? 100 : 100000;
        for (int i = Data.Runs.Num() - 1; i >= 0; i--)
        {
            bool bDone = Data.Runs[i].Outcome == "Completed";
            bool bGhost = Data.Runs[i].Outcome == "Ghost";
            bool bOk = (RunFilter == 3) ? bGhost : (!bGhost && (RunFilter == 2 || (RunFilter == 0 && bDone) || (RunFilter == 1 && !bDone)));
            if (bOk && !bAllRoutes && !IsOnRoute(Data.Runs[i], Data.Active))
                bOk = false;
            if (bOk && TimeFilter == 1 && !Data.Runs[i].Utc.Contains(Today))
                bOk = false;
            if (bOk)
                R.Add(i);
            if (R.Num() >= Limit)
                break;
        }
        if (SortMode == 2)
        {
            TArray<int> N;
            for (int i = 0; i < R.Num(); i++)
            {
                if (Data.Runs[R[i]].Note.Len() > 0)
                    N.Add(R[i]);
            }
            return N;
        }
        if (SortMode == 1)
        {
            for (int a = 1; a < R.Num(); a++)
            {
                int Key = R[a];
                float64 KeyT = (Data.Runs[Key].Outcome == "Completed" ? 0.0 : 1000000.0) + Data.Runs[Key].Time;
                int b = a - 1;
                while (b >= 0 && (Data.Runs[R[b]].Outcome == "Completed" ? 0.0 : 1000000.0) + Data.Runs[R[b]].Time > KeyT)
                {
                    R[b + 1] = R[b];
                    b--;
                }
                R[b + 1] = Key;
            }
        }
        return R;
    }

    FString SortName()
    {
        if (SortMode == 1) return "Fastest";
        if (SortMode == 2) return "Notes";
        return "Newest";
    }

    int TwoDigits(FString S)
    {
        for (int n = 0; n < 60; n++)
        {
            FString D = n < 10 ? f"0{n}" : f"{n}";
            if (D == S)
                return n;
        }
        return 0;
    }

    // Between two neighbouring runs of the list (newer above older): 0 nothing, 1 a break of over 20 minutes (new sitting), 2 another day.
    int SessionBreak(int Newer, int Older)
    {
        FString UN = Data.Runs[Newer].Utc;
        FString UO = Data.Runs[Older].Utc;
        if (UN.Len() < 19 || UO.Len() < 19)
            return 0;
        if (UN.LeftChop(9) != UO.LeftChop(9))
            return 2;
        int MN = TwoDigits(UN.RightChop(11).LeftChop(6)) * 60 + TwoDigits(UN.RightChop(14).LeftChop(3));
        int MO = TwoDigits(UO.RightChop(11).LeftChop(6)) * 60 + TwoDigits(UO.RightChop(14).LeftChop(3));
        return (MN - MO) > 20 ? 1 : 0;
    }

    void StartNote()
    {
        int Idx = SelectedRunIndex();
        if (Idx < 0)
            return;
        bNoteEdit = true;
        NoteRun = Idx;
        NoteBuf = Data.Runs[Idx].Note;
        RefreshMenu();
    }

    void NoteKeys(APlayerController PC, bool kEnter, bool kEsc, bool kBack)
    {
        if (kEsc)
        {
            bNoteEdit = false;
            RefreshMenu();
            return;
        }
        if (kEnter)
        {
            if (NoteRun >= 0 && NoteRun < Data.Runs.Num())
            {
                Data.Runs[NoteRun].Note = NoteBuf;
                SaveData();
                Flash(NoteBuf.Len() > 0 ? "Note saved" : "Note removed");
            }
            bNoteEdit = false;
            RefreshMenu();
            return;
        }
        if (kBack && NoteBuf.Len() > 0)
            NoteBuf = NoteBuf.LeftChop(1);
        if (NoteBuf.Len() < 24)
        {
            if (PollKey(PC, EKeys::A, 40, false)) NoteBuf += "a";
            if (PollKey(PC, EKeys::B, 41, false)) NoteBuf += "b";
            if (PollKey(PC, EKeys::C, 42, false)) NoteBuf += "c";
            if (PollKey(PC, EKeys::D, 43, false)) NoteBuf += "d";
            if (PollKey(PC, EKeys::E, 44, false)) NoteBuf += "e";
            if (PollKey(PC, EKeys::F, 45, false)) NoteBuf += "f";
            if (PollKey(PC, EKeys::G, 46, false)) NoteBuf += "g";
            if (PollKey(PC, EKeys::H, 47, false)) NoteBuf += "h";
            if (PollKey(PC, EKeys::I, 48, false)) NoteBuf += "i";
            if (PollKey(PC, EKeys::J, 49, false)) NoteBuf += "j";
            if (PollKey(PC, EKeys::K, 50, false)) NoteBuf += "k";
            if (PollKey(PC, EKeys::L, 51, false)) NoteBuf += "l";
            if (PollKey(PC, EKeys::M, 52, false)) NoteBuf += "m";
            if (PollKey(PC, EKeys::N, 53, false)) NoteBuf += "n";
            if (PollKey(PC, EKeys::O, 54, false)) NoteBuf += "o";
            if (PollKey(PC, EKeys::P, 55, false)) NoteBuf += "p";
            if (PollKey(PC, EKeys::Q, 56, false)) NoteBuf += "q";
            if (PollKey(PC, EKeys::R, 57, false)) NoteBuf += "r";
            if (PollKey(PC, EKeys::S, 58, false)) NoteBuf += "s";
            if (PollKey(PC, EKeys::T, 59, false)) NoteBuf += "t";
            if (PollKey(PC, EKeys::U, 60, false)) NoteBuf += "u";
            if (PollKey(PC, EKeys::V, 61, false)) NoteBuf += "v";
            if (PollKey(PC, EKeys::W, 62, false)) NoteBuf += "w";
            if (PollKey(PC, EKeys::X, 63, false)) NoteBuf += "x";
            if (PollKey(PC, EKeys::Y, 64, false)) NoteBuf += "y";
            if (PollKey(PC, EKeys::Z, 65, false)) NoteBuf += "z";
            if (PollKey(PC, EKeys::Zero, 66, false)) NoteBuf += "0";
            if (PollKey(PC, EKeys::One, 67, false)) NoteBuf += "1";
            if (PollKey(PC, EKeys::Two, 68, false)) NoteBuf += "2";
            if (PollKey(PC, EKeys::Three, 69, false)) NoteBuf += "3";
            if (PollKey(PC, EKeys::Four, 70, false)) NoteBuf += "4";
            if (PollKey(PC, EKeys::Five, 71, false)) NoteBuf += "5";
            if (PollKey(PC, EKeys::Six, 72, false)) NoteBuf += "6";
            if (PollKey(PC, EKeys::Seven, 73, false)) NoteBuf += "7";
            if (PollKey(PC, EKeys::Eight, 74, false)) NoteBuf += "8";
            if (PollKey(PC, EKeys::Nine, 75, false)) NoteBuf += "9";
            if (PollKey(PC, EKeys::SpaceBar, 76, false)) NoteBuf += " ";
            if (PollKey(PC, EKeys::Hyphen, 77, false)) NoteBuf += "-";
            if (PollKey(PC, EKeys::Period, 78, false)) NoteBuf += ".";
            if (PollKey(PC, EKeys::Comma, 79, false)) NoteBuf += ",";
        }
        RefreshMenu();
    }

    FString FilterName()
    {
        if (RunFilter == 1) return "Failed";
        if (RunFilter == 2) return "All";
        if (RunFilter == 3) return "Ghosts";
        return "Completed";
    }

    int SelectedRunIndex()
    {
        TArray<int> F = FilteredRuns();
        if (SelRun < 0 || SelRun >= F.Num())
            return -1;
        return F[SelRun];
    }

    void SetFilter(int F)
    {
        RunFilter = F;
        SelRun = 0;
        bReplay = false;
    }

    void RefreshMenu()
    {
        if (Menu == nullptr || !bMenuOpen)
            return;
        Menu.ApplyLook(Settings.Look);
        FLinearColor Accent = LookAccent();
        Menu.SetAccent(Accent);
        int A = Data.Active;
        FString RouteName = Data.Routes[A].Name;
        Menu.SetLine(Menu.Title, bTT ? f"TIME TRIAL  -  {MapName}" : f"ROUTES  -  {MapName}", VhrWhite());
        int StoredRuns = Data.Runs.Num() - CountGhosts();
        int Total = Math::Max(Data.TotalAttempts, StoredRuns);
        int Done = CountCompleted();
        Menu.SetLine(Menu.Subtitle, bTT ? "Routebook is off while this mode is on. F7 brings it back." : f"Active route: {RouteName}      {Total} attempts      {Done} completed", VhrGrey());
        TArray<FString> TabNames;
        TabNames.Add("1 RUNS");
        TabNames.Add("2 MAP");
        TabNames.Add("3 STATS");
        TabNames.Add("4 SETTINGS");
        TabNames.Add("5 ALL");
        for (int i = 0; i < VhrTab::Count; i++)
            Menu.SetLine(Menu.Tabs[i], (bTT || i >= TabCount()) ? "" : TabNames[i], i == Tab ? Accent : VhrGrey());
        // RUNS and ALL each remember their own filter, so looking at ghosts on one page does not change the other.
        if (Tab != LastShownTab)
        {
            if (LastShownTab == VhrTab::All)
                FilterOnAll = RunFilter;
            else if (LastShownTab == VhrTab::Runs)
                FilterOnRuns = RunFilter;
            if (Tab == VhrTab::All)
                RunFilter = FilterOnAll;
            else if (Tab == VhrTab::Runs && !bKeepGhostFilter)
                RunFilter = FilterOnRuns;
            bKeepGhostFilter = false;
            LastShownTab = Tab;
        }
        Menu.ClearRows();
        Menu.KeyClear();
        if (!bTT && View == 0)
        {
            FLinearColor Brk = FLinearColor(1, 1, 1, 0.22);
            FString KeyRef = RefName();
            if (Tab == VhrTab::Runs)
            {
                // Under the run list: what the colours and bars of the list mean.
                Menu.UseBar(28, 730, 930, 1, Brk);
                Menu.KeyItem(725, VHR_ROW_Y, f"gap to {KeyRef}", VhrGrey(), false);
                Menu.KeyItem(30, 738, f"vs {KeyRef}:", VhrGrey(), false);
                Menu.KeyItem(120, 738, "on it", VhrGold(), true);
                Menu.KeyItem(230, 738, "<0.15", GapColour(0.05), true);
                Menu.KeyItem(345, 738, "<0.4", GapColour(0.2), true);
                Menu.KeyItem(445, 738, "further off", GapColour(0.9), true);
                Menu.KeyItem(30, 760, f"Bar = gap to your {KeyRef}, longer = slower.  * = has a path (MAP tab)", VhrGrey(), false);
                // Under the section table: what the small bars mean.
                Menu.KeyItem(VHR_RIGHT_X, 600, "faster", DiffColour(-0.1), true);
                Menu.KeyItem(VHR_RIGHT_X + 130, 600, "up to 0.05 slower", DiffColour(0.02), true);
                Menu.KeyItem(VHR_RIGHT_X + 390, 600, "slower", DiffColour(0.1), true);
                Menu.KeyItem(VHR_RIGHT_X, 624, f"bars: left = faster than {KeyRef}, right = slower", VhrGrey(), false);
                Menu.UseBar(VHR_RIGHT_X, 654, 660, 1, Brk);
            }
            else if (Tab == VhrTab::All)
            {
                Menu.UseBar(350, 730, 710, 1, Brk);
                Menu.KeyItem(350, 738, f"Time colour = gap to your {KeyRef}.   * = has a path", VhrGrey(), false);
                Menu.KeyItem(350, 762, "PB", VhrGold(), true);
                Menu.KeyItem(430, 762, "<0.15", GapColour(0.05), true);
                Menu.KeyItem(550, 762, "<0.4", GapColour(0.2), true);
                Menu.KeyItem(660, 762, "further off", GapColour(0.9), true);
            }
            else if (Tab == VhrTab::Map)
            {
                Menu.UseBar(VHR_RIGHT_X, 641, 640, 1, Brk);
                Menu.KeyItem(VHR_RIGHT_X, 649, "reference run", FLinearColor(0.75, 0.75, 0.78, 1), true);
                Menu.KeyItem(VHR_RIGHT_X + 170, 649, "you faster", DiffColour(-0.1), true);
                Menu.KeyItem(VHR_RIGHT_X + 330, 649, "a bit slower", DiffColour(0.02), true);
                Menu.KeyItem(VHR_RIGHT_X + 540, 649, "slower", DiffColour(0.1), true);
                Menu.KeyItem(VHR_RIGHT_X, 676, "checkpoint", FLinearColor(0.3, 0.85, 1.0, 1), true);
                Menu.KeyItem(VHR_RIGHT_X + 170, 676, "cursor", VhrWhite(), true);
                Menu.KeyItem(VHR_RIGHT_X + 290, 676, "selected", Accent, true);
            }
        }
        Menu.SetButtons(ButtonLabels());
        Menu.SetAllLayout(!bTT && View == 0 && Tab == VhrTab::All);
        if (View == 1)
            Menu.PlaceMap(990, 360, 640, 400);
        else if (View != 0)
            Menu.PlaceMap(28, 132, 920, 640);
        else if (Tab == VhrTab::All)
            Menu.PlaceMap(1075, 537, 575, 233);
        else if (Tab == VhrTab::Stats)
            Menu.PlaceMap(990, 684, 660, 130);
        else if (Tab == VhrTab::Runs)
            Menu.PlaceMap(990, 664, 660, 112);
        else
            Menu.PlaceMap(28, 132, 920, 640);
        Menu.ShowMap(!bTT && (View != 0 || Tab == VhrTab::Map || Tab == VhrTab::All || Tab == VhrTab::Stats || Tab == VhrTab::Runs));
        if (bTT)
            PageTrial(Accent);
        else if (View != 0)
            PageView(Accent);
        else if (Tab == VhrTab::Runs)
            PageRuns(Accent);
        else if (Tab == VhrTab::All)
            PageAll(Accent);
        else if (Tab == VhrTab::Map)
            PageMap(Accent);
        else if (Tab == VhrTab::Routes)
            PageRoutes(Accent);
        else if (Tab == VhrTab::Stats)
            PageStats(Accent);
        else
            PageSettings(Accent);
    }

    int CountGhosts()
    {
        int N = 0;
        for (int i = 0; i < Data.Runs.Num(); i++)
        {
            if (Data.Runs[i].Outcome == "Ghost")
                N++;
        }
        return N;
    }

    int CountCompleted()
    {
        int N = 0;
        for (int i = 0; i < Data.Runs.Num(); i++)
        {
            if (Data.Runs[i].Outcome == "Completed")
                N++;
        }
        return N;
    }

    FString Pad(FString S, int Width)
    {
        FString Out = S;
        while (Out.Len() < Width)
            Out += " ";
        return Out;
    }

    // ---- RUNS ----
    FString RunLine(int Idx, int ListPos, bool bSel, bool bCompact = false)
    {
        int A = Data.Active;
        int Id = Data.Runs[Idx].Id;
        FString T = TimeText(Data.Runs[Idx].Time);
        FString Tags = "";
        for (int r = 0; r < Data.Routes.Num(); r++)
        {
            if (Data.Routes[r].PbRunId == Id)
                Tags += " PB";
            if (Data.Routes[r].RefRunId == Id && r == A)
                Tags += " REF";
        }
        if (Id == CmpRunId)
            Tags += " CMP";
        if (Data.Runs[Idx].Points.Num() > 1 || Data.Runs[Idx].Outcome == "Ghost")
            Tags += " *";
        FString NoteTxt = Data.Runs[Idx].Note;
        if (NoteTxt.Len() > 14)
            NoteTxt = NoteTxt.LeftChop(NoteTxt.Len() - 14);
        if (NoteTxt.Len() > 0)
            Tags += f"  {NoteTxt}";
        FString Outcome = Data.Runs[Idx].Outcome;
        if (Outcome == "Ghost")
        {
            FString Who = Data.Runs[Idx].Who;
            Outcome = Who.Len() > 10 ? Who.LeftChop(Who.Len() - 10) : Who;
        }
        FString RouteName = Data.Runs[Idx].Route;
        FString UtcFull = Data.Runs[Idx].Utc;
        FString UkTime = UtcFull.RightChop(11).LeftChop(3).Replace(".", ":");
        FString UkDayStr = UkDay(UtcFull.LeftChop(9));
        FString When = f"{UkDayStr} {UkTime}";
        FString OutStr = Pad(Outcome, 10);
        FString RouteStr = Pad(RouteName, 9);
        FString IdStr = Pad(f"#{Id}", 6);
        FString Mark = bSel ? ">" : " ";
        if (!bCompact)
        {
            // Runs page: time, how far off the PB, when. The run number lives in the detail on the right.
            FString GapStr = Pad(Outcome == "Completed" ? "" : Outcome, 9);
            float64 Gp = GapToPb(Idx);
            if (Gp > -900)
                GapStr = Pad(Gp == 0 ? "PB" : SignedTime(Gp), 9);
            FString WhenStr = FriendlyWhen(Data.Runs[Idx].Utc);
            if (bAllRoutes)
                return f"{Mark} {T}  {GapStr} {WhenStr}  {RouteStr}{Tags}";
            return f"{Mark} {T}  {GapStr} {WhenStr}{Tags}";
        }
        if (bCompact)
        {
            FString OutShort = Pad(Outcome == "Completed" ? "Done" : Outcome, 8);
            if (bAllRoutes)
                return f"{Mark}{IdStr} {T} {OutShort} {RouteStr} {When}{Tags}";
            return f"{Mark}{IdStr} {T}  {OutShort} {When}{Tags}";
        }
        return f"{Mark} {IdStr} {T}   {OutStr} {RouteStr} {When}{Tags}";
    }

    // Seconds this run was slower than the PB of the active route; -999 when it does not apply (not finished, other route, no PB).
    float64 GapToPb(int Idx)
    {
        int A = Data.Active;
        float64 RefT = RefTimeFor(A);
        if (Data.Runs[Idx].Outcome != "Completed" || RefT <= 0 || !IsOnRoute(Data.Runs[Idx], A))
            return -999;
        return Math::Max(0.0, Data.Runs[Idx].Time - RefT);
    }

    // What everything is compared with (setting "Compare against"): the PB, the sum of best (any attempt) or the sum of best of finished runs.
    FString RefName()
    {
        if (Settings.CompareMode == 1) return "SoB";
        if (Settings.CompareMode == 2) return "SoB runs";
        return "PB";
    }

    // Total time of that reference; 0 when there is none yet.
    float64 RefTimeFor(int A)
    {
        if (Settings.CompareMode == 1) return Math::Max(0.0, BestToFinish(A, 0, false));
        if (Settings.CompareMode == 2) return Math::Max(0.0, BestToFinish(A, 0, true));
        return Data.Routes[A].PbRunId >= 0 ? Data.Routes[A].PbTime : 0.0;
    }

    // Cumulative section times of the reference (like PbSplits); empty when not every section is known.
    TArray<float64> RefCum(int A)
    {
        TArray<float64> Out;
        if (Settings.CompareMode == 0)
            return Data.Routes[A].PbSplits;
        int Sec = Data.Routes[A].Gates.Num() + 1;
        float64 C = 0;
        for (int k = 0; k < Sec; k++)
        {
            float64 G = -1;
            if (Settings.CompareMode == 1 && Data.Routes[A].GoldRunIds.Num() == Sec && Data.Routes[A].Golds.Num() == Sec && Data.Routes[A].GoldRunIds[k] != -1)
                G = Data.Routes[A].Golds[k];
            if (Settings.CompareMode == 2 && Data.Routes[A].RunGoldRunIds.Num() == Sec && Data.Routes[A].RunGolds.Num() == Sec && Data.Routes[A].RunGoldRunIds[k] >= 0)
                G = Data.Routes[A].RunGolds[k];
            if (G < 0)
            {
                Out.Empty();
                return Out;
            }
            C += G;
            Out.Add(C);
        }
        return Out;
    }

    // Traffic light: gold = on the reference, green = within 0.15 s, amber = within 0.4 s, red = further off.
    FLinearColor GapColour(float64 Gap)
    {
        if (Gap <= 0.0005) return VhrGold();
        if (Gap < 0.15) return VhrGreen();
        if (Gap < 0.4) return FLinearColor(1.0, 0.42, 0.0, 1);
        return FLinearColor(1.0, 0.25, 0.25, 1);
    }

    // Day / month (UK) from a day stamp "2026.12.12": gives "12/12".
    FString UkDay(FString Day)
    {
        FString Dd = Day.RightChop(8);
        FString Mo = Day.RightChop(5).LeftChop(3);
        return f"{Dd}/{Mo}";
    }

    // "today 02:43" or "11/12 11:11" from the run's saved stamp (2026.12.12-02.43.48).
    FString FriendlyWhen(FString Utc)
    {
        FString Day = Utc.LeftChop(9);
        FString NowDay = FDateTime::UtcNow().ToString().LeftChop(9);
        FString Hm = Utc.RightChop(11).LeftChop(3).Replace(".", ":");
        FString DayTxt = Day == NowDay ? "today" : UkDay(Day);
        return f"{DayTxt} {Hm}";
    }

    // Per section: how much faster (negative) or slower (positive) this run was than the marked run, else the PB. 999 = unknown.
    TArray<float64> SectionDiffs(int Idx)
    {
        TArray<float64> Out;
        EnsureGhostPath(Idx);
        EnsureGhostPath(CmpIndex());
        int A = Data.Active;
        TArray<float64> S = RunSplits(Idx, A);
        int Sections = Data.Routes[A].Gates.Num() + 1;
        if (S.Num() != Sections)
            return Out;
        TArray<float64> Rf;
        int Ci = CmpIndex();
        if (Ci >= 0 && Ci != Idx)
        {
            TArray<float64> CS = RunSplits(Ci, A);
            if (CS.Num() == Sections)
                Rf = CS;
        }
        if (Rf.Num() == 0)
        {
            TArray<float64> RC = RefCum(A);
            if (RC.Num() == Sections)
                Rf = RC;
        }
        if (Rf.Num() != Sections)
            return Out;
        for (int k = 0; k < Sections; k++)
        {
            float64 From = k == 0 ? 0 : S[k - 1];
            float64 RfFrom = k == 0 ? 0 : Rf[k - 1];
            bool bBad = S[k] < 0 || From < 0 || Rf[k] < 0 || RfFrom < 0 || (Data.Runs[Idx].Outcome != "Completed" && k == Sections - 1);
            Out.Add(bBad ? 999.0 : (S[k] - From) - (Rf[k] - RfFrom));
        }
        return Out;
    }

    FLinearColor DiffColour(float64 D)
    {
        if (D <= 0.0) return VhrGreen();
        if (D < 0.05) return FLinearColor(1.0, 0.42, 0.0, 1);
        return FLinearColor(1.0, 0.25, 0.25, 1);
    }

    // The colour of one point of a run's path: green where that section beat the reference, red where it lost time.
    FLinearColor PathDotColour(int Idx, int PointIdx, TArray<float64> Splits, TArray<float64> Diffs, FLinearColor Fallback)
    {
        if (Diffs.Num() == 0 || PointIdx >= Data.Runs[Idx].Times.Num())
            return Fallback;
        float64 T = Data.Runs[Idx].Times[PointIdx];
        for (int k = 0; k < Diffs.Num() && k < Splits.Num(); k++)
        {
            if (Splits[k] < 0 || T <= Splits[k])
                return Diffs[k] > 900 ? Fallback : DiffColour(Diffs[k]);
        }
        return Fallback;
    }

    FString SecName(int K, int Sections)
    {
        int No = K + 1;
        return K == Sections - 1 ? "Finish" : f"S{No}";
    }

    FLinearColor RunColour(int Idx, bool bSel, FLinearColor Accent)
    {
        int Id = Data.Runs[Idx].Id;
        FLinearColor C = Data.Runs[Idx].Outcome == "Completed" ? VhrWhite() : VhrGrey();
        float64 Gp = GapToPb(Idx);
        if (Gp > -900)
            C = GapColour(Gp);
        for (int r = 0; r < Data.Routes.Num(); r++)
        {
            if (Data.Routes[r].PbRunId == Id)
                C = VhrGold();
        }
        if (bSel)
            C = Accent;
        return C;
    }

    void PageRuns(FLinearColor Accent)
    {
        TArray<int> F = FilteredRuns();
        int Count = F.Num();
        FString Fn = FilterName();
        if (Count == 0)
        {
            Menu.BeginMap();
            Menu.EndMap();
            Menu.SetLine(Menu.Left[0], f"No {Fn} runs on this map yet.", VhrGrey());
            Menu.SetLine(Menu.Footer, "F  change the filter (Completed / Failed / All)", VhrGrey());
            return;
        }
        SelRun = Math::Min(SelRun, Count - 1);
        int Rows = VHR_ROWS - 1;
        int First = Math::Max(0, Math::Min(SelRun - (Rows >> 1), Count - Rows));
        // Column headers (row 0); the runs start on row 1.
        FString HdrRef = RefName();
        FString HdrGap = Pad(Settings.CompareMode == 0 ? "vs PB" : "vs ref", 9);
        Menu.SetLine(Menu.Left[0], f"  TIME      {HdrGap} WHEN         NOTE", VhrGrey());
        for (int row = 0; row < Rows; row++)
        {
            int ListPos = First + row;
            if (ListPos >= Count)
                break;
            int Idx = F[ListPos];
            Menu.SetLine(Menu.Left[row + 1], RunLine(Idx, ListPos, ListPos == SelRun), RunColour(Idx, ListPos == SelRun, Accent));

            float64 Gp = GapToPb(Idx);
            if (Gp > -900)
            {
                // The bar is the gap to the PB: a gold square for the PB itself, longer = slower.
                float64 BarX = bAllRoutes ? 845.0 : 725.0;
                float64 BarMax = bAllRoutes ? 100.0 : 200.0;
                float64 BarW = Gp <= 0.0005 ? 10.0 : 8.0 + Math::Min(Gp, 1.5) / 1.5 * BarMax;
                FLinearColor BC = GapColour(Gp);
                Menu.UseBar(BarX, VHR_ROW_Y + (row + 1) * VHR_ROW_H + 6, BarW, 13, FLinearColor(BC.R, BC.G, BC.B, 0.8));
            }
        }
        RunDetail(SelectedRunIndex(), Accent);
        DrawGapChart(SelectedRunIndex(), Accent);
        if (bPickCompare)
            Menu.SetLine(Menu.Footer2, "NOW CLICK THE RUN TO COMPARE WITH   (Backspace cancels)", Accent);
        FString SortStr = SortName();
        Menu.SetLine(Menu.Footer, f"{Fn} ({Count}), {SortStr}.  F filter  S sort  N note  Up / Down run  Left / Right section  C compare  P replay  Enter reference", VhrGrey());
        if (bNoteEdit && NoteRun >= 0 && NoteRun < Data.Runs.Num())
        {
            int NoteId = Data.Runs[NoteRun].Id;
            Menu.SetLine(Menu.Footer2, f"NOTE for run #{NoteId}:  {NoteBuf}_      Enter save    Esc cancel    Backspace delete", Accent);
        }
        else if (!bPickCompare)
            Menu.SetLine(Menu.Footer2, "Delete  remove run      F6 / Backspace  close", VhrGrey());
    }

    bool bDetailToCol3 = false;
    UTextBlock RightRow(int I)
    {
        return bDetailToCol3 ? Menu.Col3[I] : Menu.Right[I];
    }

    void RunDetail(int Idx, FLinearColor Accent)
    {
        if (Idx < 0)
            return;
        EnsureGhostPath(Idx);
        int A = Data.Active;
        int Id = Data.Runs[Idx].Id;
        FString T = TimeText(Data.Runs[Idx].Time);
        FString Outcome = Data.Runs[Idx].Outcome;
        FString Path = Data.Runs[Idx].Points.Num() > 1 ? "path" : "no path";
        Menu.SetLine(RightRow(0), f"RUN #{Id}  {T}  {Outcome}  ({Path})", Accent);
        FString RouteName = Data.Routes[A].Name;
        TArray<float64> S = RunSplits(Idx, A);
        int Sections = Data.Routes[A].Gates.Num() + 1;
        if (S.Num() != Sections)
        {
            Menu.SetLine(RightRow(1), f"No section data against {RouteName}", VhrGrey());
            return;
        }
        // What the run is measured against: the marked run if there is one, otherwise the PB.
        TArray<float64> Rf;
        FString RfName = RefName();
        bool bRefIsPb = Settings.CompareMode == 0;
        int Ci = CmpIndex();
        float64 RfTime = RefTimeFor(A);
        bool bHaveRf = RfTime > 0;
        if (Ci >= 0 && Ci != Idx)
        {
            TArray<float64> CS = RunSplits(Ci, A);
            if (CS.Num() == Sections)
            {
                Rf = CS;
                int CmpId = Data.Runs[Ci].Id;
                RfName = f"#{CmpId}";
                RfTime = Data.Runs[Ci].Time;
                bHaveRf = Data.Runs[Ci].Outcome == "Completed";
            }
        }
        if (Rf.Num() == 0)
        {
            TArray<float64> RC = RefCum(A);
            if (RC.Num() == Sections)
                Rf = RC;
        }
        if (bHaveRf && Outcome == "Completed")
        {
            float64 D = Data.Runs[Idx].Time - RfTime;
            FString DS = SignedTime(D);
            Menu.SetLine(RightRow(1), f"vs {RfName} {DS}   ({RouteName})", D <= 0 ? VhrGreen() : VhrRed());
        }
        FString Head = f"SECTION   TIME      vs {RfName}";
        FString Head2 = bDetailToCol3 ? f"{Head}      AVG speed" : Head;
        Menu.SetLine(RightRow(2), Head2, VhrGrey());
        int Lines = Math::Min(Sections, VHR_ROWS - 5);
        TArray<float64> Diffs = SectionDiffs(Idx);
        float64 BarMid = bDetailToCol3 ? VHR_RIGHT_X + 600 : VHR_RIGHT_X + 470;
        if (!bDetailToCol3 && Diffs.Num() == Sections)
        {
            Menu.UseBar(BarMid, VHR_ROW_Y + 3 * VHR_ROW_H + 3, 1, Lines * VHR_ROW_H, FLinearColor(1, 1, 1, 0.3));
        }
        for (int k = 0; k < Lines; k++)
        {
            float64 From = k == 0 ? 0 : S[k - 1];
            int No = k + 1;
            FString Nm = k == Sections - 1 ? "Finish" : f"S{No}";
            FString Cur = k == SelSection ? ">" : " ";
            if (S[k] < 0 || From < 0 || (Outcome != "Completed" && k == Sections - 1))
            {
                FString NameStr = Pad(Nm, 9);
                Menu.SetLine(RightRow(3 + k), f"{Cur}{NameStr} --", VhrGrey());
                continue;
            }
            float64 Sec = S[k] - From;
            FString SecStr = SecondsText(Sec);
            FString Vs = "";
            FLinearColor C = VhrWhite();
            bool bGoldSec = false;
            if (Rf.Num() == Sections && Rf[k] >= 0 && (k == 0 || Rf[k - 1] >= 0))
            {
                float64 RfFrom = k == 0 ? 0 : Rf[k - 1];
                float64 D = Sec - (Rf[k] - RfFrom);
                Vs = SignedTime(D);
                C = D <= 0 ? VhrGreen() : VhrRed();
            }
            if (bRefIsPb && RfName == "PB" && Data.Routes[A].GoldRunIds.Num() == Sections && Data.Routes[A].GoldRunIds[k] == Id)
                bGoldSec = true;
            if (bGoldSec)
                C = VhrGold();
            FString Avg = "";
            if (bDetailToCol3 && Data.Runs[Idx].Points.Num() > 1)
            {
                FVector St = SectionStats(Idx, From, S[k]);
                int Mps = Math::RoundToInt(St.Z);
                Avg = f"{Mps}";
            }
            if (!bDetailToCol3 && Diffs.Num() == Sections && Diffs[k] < 900)
            {
                // Green to the left where this section beat the reference, red to the right where it lost time (full bar = 0.3 s).
                float64 Dd = Diffs[k];
                float64 Bw = Math::Max(3.0, Math::Min(Math::Abs(Dd), 0.3) / 0.3 * 80.0);
                FLinearColor Bc = bGoldSec ? VhrGold() : DiffColour(Dd);
                float64 By = VHR_ROW_Y + (3 + k) * VHR_ROW_H + 6;
                Menu.UseBar(Dd <= 0 ? BarMid - Bw : BarMid + 1, By, Bw, 13, FLinearColor(Bc.R, Bc.G, Bc.B, 0.85));
            }
            if (k == SelSection)
                C = Accent;
            FString NameStr = Pad(Nm, 9);
            FString SecPad = Pad(SecStr, 9);
            FString VsPad = Pad(Vs, 12);
            Menu.SetLine(RightRow(3 + k), f"{Cur}{NameStr} {SecPad} {VsPad} {Avg}", C);
        }
        // One-line verdict: where this run lost the most time and where it gained.
        if (Diffs.Num() == Sections && Lines + 6 < VHR_ROWS)
        {
            if (!bDetailToCol3 && Data.Runs[Idx].Points.Num() > 1 && SelSection < Sections && S[SelSection] >= 0)
            {
                float64 SFrom = SelSection == 0 ? 0.0 : S[SelSection - 1];
                if (SFrom >= 0)
                {
                    FVector Ss = SectionStats(Idx, SFrom, S[SelSection]);
                    int SecN = SelSection + 1;
                    int Avs = Math::RoundToInt(Ss.Z);
                    int Tps = Math::RoundToInt(Ss.Y);
                    int Lpm = Math::RoundToInt(Ss.X / 100.0);
                    Menu.SetLine(RightRow(3 + Lines), f"S{SecN}:  avg speed {Avs}   top {Tps}   path {Lpm} m", VhrGrey());
                }
            }
            TArray<bool> Used;
            for (int k = 0; k < Sections; k++)
                Used.Add(false);
            FString Lost = "";
            FString Gained = "";
            for (int pass = 0; pass < 2; pass++)
            {
                int Bk = -1;
                float64 Bd = 0.02;
                for (int k = 0; k < Sections; k++)
                {
                    if (!Used[k] && Diffs[k] < 900 && Diffs[k] > Bd)
                    {
                        Bd = Diffs[k];
                        Bk = k;
                    }
                }
                if (Bk >= 0)
                {
                    Used[Bk] = true;
                    FString Nm = SecName(Bk, Sections);
                    FString Dt = SignedTime(Bd);
                    Lost += f"{Nm} {Dt}   ";
                }
            }
            for (int pass = 0; pass < 2; pass++)
            {
                int Bk = -1;
                float64 Bd = -0.02;
                for (int k = 0; k < Sections; k++)
                {
                    if (!Used[k] && Diffs[k] < 900 && Diffs[k] < Bd)
                    {
                        Bd = Diffs[k];
                        Bk = k;
                    }
                }
                if (Bk >= 0)
                {
                    Used[Bk] = true;
                    FString Nm = SecName(Bk, Sections);
                    FString Dt = SignedTime(Bd);
                    Gained += f"{Nm} {Dt}   ";
                }
            }
            if (Lost.Len() > 0)
                Menu.SetLine(RightRow(4 + Lines), f"Lost time:  {Lost}", VhrRed());
            if (Gained.Len() > 0)
                Menu.SetLine(RightRow(5 + Lines), f"Gained:  {Gained}", VhrGreen());
        }
        // Scanned section: both runs side by side.
        if (Ci >= 0 && Ci != Idx && Data.Runs[Idx].Points.Num() > 1 && Data.Runs[Ci].Points.Num() > 1)
        {
            float64 A0 = SectionStart(Idx, SelSection);
            float64 A1 = SectionEnd(Idx, SelSection);
            float64 B0 = SectionStart(Ci, SelSection);
            float64 B1 = SectionEnd(Ci, SelSection);
            if (A0 >= 0 && B0 >= 0)
            {
                FVector Sa = SectionStats(Idx, A0, A1);
                FVector Sb = SectionStats(Ci, B0, B1);
                int SecNo = SelSection + 1;
                int La = Math::RoundToInt(Sa.X / 100.0);
                int Lb = Math::RoundToInt(Sb.X / 100.0);
                int Ma = Math::RoundToInt(Sa.Y);
                int Mb = Math::RoundToInt(Sb.Y);
                int CmpId2 = Data.Runs[Ci].Id;
                Menu.SetLine(RightRow(6 + Lines), f"S{SecNo}: path {La}/{Lb} m, top {Ma}/{Mb}", VhrGrey());
            }
        }
    }

    // How far ahead / behind the reference this run was at the end of each section, as a line under the section table.
    void DrawGapChart(int Idx, FLinearColor Accent)
    {
        Menu.BeginMap();
        if (Idx >= 0)
        {
            TArray<float64> Df = SectionDiffs(Idx);
            int N = Df.Num();
            bool bOk = N > 1;
            for (int k = 0; k < N; k++)
            {
                if (Df[k] > 900)
                    bOk = false;
            }
            if (bOk)
            {
                float64 CW = 660.0;
                float64 Mid = 62.0;
                float64 Half = 32.0;
                TArray<float64> Cum;
                float64 Acc = 0;
                float64 M = 0.1;
                for (int k = 0; k < N; k++)
                {
                    Acc += Df[k];
                    Cum.Add(Acc);
                    M = Math::Max(M, Math::Abs(Acc));
                }
                FString RefLabel = RefName();
                Menu.Label(0, 0, f"GAP TO {RefLabel} OVER THE RUN   (above the line = ahead)", 12, Accent);
                float64 PX = 8.0;
                float64 PY = Mid;
                for (int k = 0; k < N; k++)
                {
                    float64 X1 = 8.0 + (k + 1) * 1.0 / N * (CW - 130.0);
                    float64 Y1 = Mid + Cum[k] / M * Half;
                    FLinearColor Sc = DiffColour(Df[k]);
                    for (int s = 1; s <= 8; s++)
                    {
                        float64 F = s / 8.0;
                        Menu.Dot(PX + (X1 - PX) * F, PY + (Y1 - PY) * F, 3, Sc, true);
                    }
                    Menu.Dot(X1, Y1, 8, Sc, true);
                    PX = X1;
                    PY = Y1;
                }
                FString EndGap = SignedTime(Cum[N - 1]);
                Menu.Label(PX + 12, PY - 9, EndGap, 12, DiffColour(Cum[N - 1]));
            }
        }
        Menu.EndMap();
        Menu.UseBar(VHR_RIGHT_X, 664 + 62, 600, 1, FLinearColor(1, 1, 1, 0.3));
    }

    // ---- ALL ("Everything" layout): routes + filter + on-screen switches | runs | detail, map and replay ----
    void PageAll(FLinearColor Accent)
    {
        int A = Data.Active;
        TArray<int> F = FilteredRuns();
        int Count = F.Num();
        FString Fn = FilterName();
        AllLeftAct.Empty();
        int Row = 0;

        // Left column: routes, filters, on-screen switches, look. Every row is clickable.
        int LHov = (HoverKey >= 100 && HoverKey < 200) ? HoverKey - 100 : -1;
        FLinearColor HovC = FLinearColor(Accent.R * 0.6 + 0.4, Accent.G * 0.6 + 0.4, Accent.B * 0.6 + 0.4, 1);
        Menu.SetLine(Menu.Left[Row], "ROUTES", Accent);
        AllLeftAct.Add(-1);
        Row++;
        for (int r = 0; r < Data.Routes.Num() && r < 3; r++)
        {
            FString Nm = Data.Routes[r].Name;
            FString Pb = Data.Routes[r].PbRunId >= 0 ? TimeText(Data.Routes[r].PbTime) : "--";
            FString Mark = r == A ? ">" : " ";
            Menu.SetLine(Menu.Left[Row], f"{Mark} {Nm}  {Pb}", r == A ? Accent : (LHov == Row ? HovC : VhrWhite()));
            AllLeftAct.Add(100 + r);
            Row++;
        }
        Menu.SetLine(Menu.Left[Row], "+ New route", LHov == Row ? HovC : VhrGrey());
        AllLeftAct.Add(400);
        Row++;
        Menu.SetLine(Menu.Left[Row], "SHOW", Accent);
        AllLeftAct.Add(-1);
        Row++;
        for (int f = 0; f < 4; f++)
        {
            FString Name = f == 0 ? "Completed" : (f == 1 ? "Restarted / left" : (f == 2 ? "All attempts" : "Downloaded ghosts"));
            FString Mark = f == RunFilter ? ">" : " ";
            Menu.SetLine(Menu.Left[Row], f"{Mark} {Name}", f == RunFilter ? Accent : (LHov == Row ? HovC : VhrWhite()));
            AllLeftAct.Add(200 + f);
            Row++;
        }
        Menu.SetLine(Menu.Left[Row], "WHEN", Accent);
        AllLeftAct.Add(-1);
        Row++;
        for (int w = 0; w < 3; w++)
        {
            FString Name = w == 0 ? "All time" : (w == 1 ? "Today" : "Last 100");
            FString Mark = w == TimeFilter ? ">" : " ";
            Menu.SetLine(Menu.Left[Row], f"{Mark} {Name}", w == TimeFilter ? Accent : (LHov == Row ? HovC : VhrWhite()));
            AllLeftAct.Add(500 + w);
            Row++;
        }
        FString RouteMode = bAllRoutes ? "all routes" : "this route";
        Menu.SetLine(Menu.Left[Row], f"Runs from: {RouteMode}", LHov == Row ? HovC : VhrWhite());
        AllLeftAct.Add(600);
        Row++;
        Menu.SetLine(Menu.Left[Row], "ON SCREEN", Accent);
        AllLeftAct.Add(-1);
        Row++;
        TArray<int> Hud;
        Hud.Add(2);
        Hud.Add(20);
        Hud.Add(23);
        Hud.Add(24);
        for (int h = 0; h < Hud.Num(); h++)
        {
            FString Item = SettingLabel(Hud[h]).RightChop(0);
            Item = Item.Replace("   ", " ").Replace("   ", " ").Replace("  ", " ");
            Menu.SetLine(Menu.Left[Row], Item, LHov == Row ? HovC : VhrWhite());
            AllLeftAct.Add(Hud[h]);
            Row++;
        }
        FString LookNm = LookName(Settings.Look);
        Menu.SetLine(Menu.Left[Row], f"Look: {LookNm}", LHov == Row ? HovC : VhrWhite());
        AllLeftAct.Add(300);

        // Middle column: the runs.
        FString WhenNm = TimeFilter == 1 ? "today" : (TimeFilter == 2 ? "last 100" : "all time");
        FString RouteNm2 = bAllRoutes ? "all routes" : Data.Routes[A].Name;
        Menu.SetLine(Menu.Mid[0], f"RUNS  -  {Fn}, {WhenNm}, {RouteNm2}  ({Count})", Accent);
        int MHov = (HoverKey >= 200 && HoverKey < 300) ? HoverKey - 200 : -1;
        if (Count == 0)
            Menu.SetLine(Menu.Mid[2], "Nothing here. Try another filter on the left.", VhrGrey());
        else
        {
            FString HdrId = Pad("RUN", 6);
            FString HdrT = Pad("TIME", 8);
            FString HdrR = Pad("RESULT", 8);
            FString HdrRoute = bAllRoutes ? Pad("ROUTE", 9) + " " : "";
            Menu.SetLine(Menu.Mid[1], f" {HdrId} {HdrT}  {HdrR} {HdrRoute}WHEN", VhrGrey());
        }
        SelRun = Math::Max(0, Math::Min(SelRun, Count - 1));
        int Rows = VHR_ROWS - 2;
        int First = Math::Max(0, Math::Min(SelRun - (Rows >> 1), Count - Rows));
        for (int row = 0; row < Rows; row++)
        {
            int ListPos = First + row;
            if (ListPos >= Count)
                break;
            int Idx = F[ListPos];
            FLinearColor RC = RunColour(Idx, ListPos == SelRun, Accent);
            if (MHov == 2 + row && ListPos != SelRun)
                RC = FLinearColor(0.75 + RC.R * 0.25, 0.75 + RC.G * 0.25, 0.75 + RC.B * 0.25, 1);
            Menu.SetLine(Menu.Mid[2 + row], RunLine(Idx, ListPos, ListPos == SelRun, true), RC);
        }

        // Right column: the selected run, its sections (click one), then the route map with both runs.
        bDetailToCol3 = true;
        int Sel = SelectedRunIndex();
        RunDetail(Sel, Accent);
        bDetailToCol3 = false;
        int Other = Sel >= 0 ? ReplayOther(Sel) : -1;
        if (bReplay && Sel >= 0 && Other >= 0)
        {
            float64 TA = SectionStart(Sel, SelSection) + ReplayT;
            float64 TB = SectionStart(Other, SelSection) + ReplayT;
            float64 SpA = (PosAt(Sel, TA + 0.1) - PosAt(Sel, TA - 0.1)).Size() / 0.2;
            float64 SpB = (PosAt(Other, TB + 0.1) - PosAt(Other, TB - 0.1)).Size() / 0.2;
            int IA = Math::RoundToInt(SpA);
            int IB = Math::RoundToInt(SpB);
            int Gap = Math::RoundToInt((PosAt(Sel, TA) - PosAt(Other, TB)).Size() / 100.0);
            FString Clock = SecondsText(ReplayT);
            FString Paused = bReplayPaused ? "  paused" : "";
            Menu.SetLine(Menu.Col3[14], f"A {IA}   B {IB}   gap {Gap} m   {Clock}   x{ReplaySpeed}{Paused}", Accent);
        }
        else if (Sel >= 0 && Other < 0)
            Menu.SetLine(Menu.Col3[14], "Mark a second run with a path (C) to race them, or set a reference.", VhrGrey());
        DrawAllPlot(Sel, Other, 575, 233, Accent);
        if (bPickCompare)
            Menu.SetLine(Menu.Footer, "NOW CLICK THE RUN TO COMPARE WITH   (Backspace cancels)", Accent);
        else
            Menu.SetLine(Menu.Footer, "Click a run to see how it went, a section to look closer.   Then Compare, Replay, Watch ghost or Route from run below.", VhrGrey());
        Menu.SetLine(Menu.Footer2, "Up / Down run    Left / Right section    F filter    Delete remove run    Backspace close", VhrGrey());
    }

    // Both runs' paths on one plot, the scanned section highlighted, and the replay dots.
    void DrawAllPlot(int Sel, int Other, float64 W, float64 H, FLinearColor Accent)
    {
        Menu.BeginMap();
        EnsureGhostPath(Sel);
        EnsureGhostPath(Other);
        int Basis = (Sel >= 0 && Data.Runs[Sel].Points.Num() > 1) ? Sel : Other;
        if (Basis < 0)
        {
            Menu.EndMap();
            return;
        }
        float64 MinX = 1e12;
        float64 MaxX = -1e12;
        float64 MinY = 1e12;
        float64 MaxY = -1e12;
        for (int pass = 0; pass < 2; pass++)
        {
            int R = pass == 0 ? Sel : Other;
            if (R < 0)
                continue;
            for (int i = 0; i < Data.Runs[R].Points.Num(); i++)
            {
                FVector P = Data.Runs[R].Points[i];
                MinX = Math::Min(MinX, P.Y);
                MaxX = Math::Max(MaxX, P.Y);
                MinY = Math::Min(MinY, -P.X);
                MaxY = Math::Max(MaxY, -P.X);
            }
        }
        float64 SpanX = Math::Max(MaxX - MinX, 100.0);
        float64 SpanY = Math::Max(MaxY - MinY, 100.0);
        float64 Scale = Math::Min((W - 60.0) / SpanX, (H - 40.0) / SpanY);
        float64 OffX = W * 0.5 - (MinX + MaxX) * 0.5 * Scale;
        float64 OffY = H * 0.5 - (MinY + MaxY) * 0.5 * Scale;
        if (Other >= 0 && Other != Sel)
        {
            int Step = Math::Max(1, Math::FloorToInt(Data.Runs[Other].Points.Num() / 260.0));
            for (int i = 0; i < Data.Runs[Other].Points.Num(); i += Step)
            {
                FVector P = Data.Runs[Other].Points[i];
                Menu.Dot(OffX + P.Y * Scale, OffY - P.X * Scale, 3, FLinearColor(0.85, 0.85, 0.9, 0.55), false);
            }
        }
        if (Sel >= 0 && Data.Runs[Sel].Points.Num() > 1)
        {
            int Step = Math::Max(1, Math::FloorToInt(Data.Runs[Sel].Points.Num() / 260.0));
            float64 S0 = SectionStart(Sel, SelSection);
            float64 S1 = SectionEnd(Sel, SelSection);
            TArray<float64> PSplits = RunSplits(Sel, Data.Active);
            TArray<float64> PDiffs = SectionDiffs(Sel);
            for (int i = 0; i < Data.Runs[Sel].Points.Num(); i += Step)
            {
                FVector P = Data.Runs[Sel].Points[i];
                bool bIn = i < Data.Runs[Sel].Times.Num() && Data.Runs[Sel].Times[i] >= S0 && Data.Runs[Sel].Times[i] <= S1;
                FLinearColor Dc = PathDotColour(Sel, i, PSplits, PDiffs, FLinearColor(Accent.R, Accent.G, Accent.B, bIn ? 0.95 : 0.4));
                Menu.Dot(OffX + P.Y * Scale, OffY - P.X * Scale, bIn ? 6 : 3, FLinearColor(Dc.R, Dc.G, Dc.B, bIn ? 1.0 : 0.75), false);
            }
        }
        FVector St = Data.Runs[Basis].Points[0];
        FVector En = Data.Runs[Basis].Points[Data.Runs[Basis].Points.Num() - 1];
        Menu.Dot(OffX + St.Y * Scale, OffY - St.X * Scale, 11, VhrGreen(), true);
        Menu.Dot(OffX + En.Y * Scale, OffY - En.X * Scale, 11, VhrRed(), true);
        int A = Data.Active;
        TArray<FVector> ShowGates = bUsePreview ? PreviewGates : Data.Routes[A].Gates;
        for (int g = 0; g < ShowGates.Num(); g++)
        {
            FVector P = ShowGates[g];
            float64 X = OffX + P.Y * Scale;
            float64 Y = OffY - P.X * Scale;
            FLinearColor C = g + 1 == SelSection ? Accent : FLinearColor(0.3, 0.85, 1.0, 1);
            Menu.Dot(X, Y, 8, C, true);
            int No = g + 1;
            Menu.Label(X + 8, Y - 14, f"{No}", 11, C);
        }
        if (View == 2 && bReplay && Sel >= 0 && Other >= 0)
        {
            FVector RA = PosAt(Sel, SectionStart(Sel, SelSection) + ReplayT);
            FVector RB = PosAt(Other, SectionStart(Other, SelSection) + ReplayT);
            Menu.Dot(OffX + RB.Y * Scale, OffY - RB.X * Scale, 18, VhrWhite(), true);
            Menu.Label(OffX + RB.Y * Scale + 10, OffY - RB.X * Scale - 10, "B", 13, VhrWhite());
            Menu.Dot(OffX + RA.Y * Scale, OffY - RA.X * Scale, 18, Accent, true);
            Menu.Label(OffX + RA.Y * Scale + 10, OffY - RA.X * Scale + 2, "A", 13, Accent);
        }
        Menu.EndMap();
    }

    // Click on a left-column row of the ALL page.
    void AllLeftClick(int Row)
    {
        if (Row < 0 || Row >= AllLeftAct.Num())
            return;
        int Act = AllLeftAct[Row];
        if (Act < 0)
            return;
        if (Act >= 100 && Act < 200)
        {
            SelRoute = Act - 100;
            ActivateRoute(Act - 100);
        }
        else if (Act >= 200 && Act < 300)
            SetFilter(Act - 200);
        else if (Act == 300)
            ChangeSetting(9, 1);
        else if (Act == 400)
            NewRoute();
        else if (Act >= 500 && Act < 600)
        {
            TimeFilter = Act - 500;
            SelRun = 0;
            bReplay = false;
        }
        else if (Act == 600)
        {
            bAllRoutes = !bAllRoutes;
            SelRun = 0;
            bReplay = false;
        }
        else
            ChangeSetting(Act, 1);
    }

    // ---------------------------------------------------------------- guided windows
    int RunIndexById(int Id)
    {
        for (int i = 0; i < Data.Runs.Num(); i++)
        {
            if (Data.Runs[i].Id == Id)
                return i;
        }
        return -1;
    }

    void CloseView()
    {
        View = 0;
        bReplay = false;
        bPickCompare = false;
        bUsePreview = false;
    }

    // Compare: remember the selected run, then wait for a click on the second one.
    void ClickCompare()
    {
        if (bPickCompare)
        {
            bPickCompare = false;
            Flash("Compare cancelled");
            return;
        }
        int Sel = SelectedRunIndex();
        EnsureGhostPath(Sel);
        if (Sel < 0 || Data.Runs[Sel].Points.Num() < 2)
        {
            Flash("Select a run with a stored path (*) first");
            return;
        }
        PickBaseId = Data.Runs[Sel].Id;
        PickIntent = 1;
        bPickCompare = true;
        Flash("Now click the run to compare with");
    }

    void PickRun()
    {
        int Idx = SelectedRunIndex();
        if (Idx < 0)
            return;
        EnsureGhostPath(Idx);
        int Id = Data.Runs[Idx].Id;
        if (Id == PickBaseId)
        {
            Flash("Pick a different run");
            return;
        }
        if (Data.Runs[Idx].Points.Num() < 2)
        {
            Flash("That run has no stored path - pick another");
            return;
        }
        bPickCompare = false;
        CmpRunId = Id;
        ViewAId = PickBaseId;
        ViewBId = Id;
        SelRun = Math::Max(0, SelRun);
        if (PickIntent == 2)
        {
            View = 2;
            bReplay = false;
            ToggleReplay();
        }
        else
            View = 1;
    }

    // Replay: needs two runs. Uses the marked / reference run, or asks for one.
    // ---------------------------------------------------------------- run ghosts
    // Every completed run: the game's own recording of it (it records every attempt) is saved as a ghost
    // file in Saved\RoutebookGhosts\<map>\Run_<id>. Never the game's Ghosts folder (PB / leaderboard files).
    // "Watch ghost" loads one into ghost slot 1, closes the menu while it plays, then reopens the list.
    bool bWatching = false;
    float64 WatchEnd = 0;

    FString RunGhostBase(int Id)
    {
        UGhostReplaySubsystem GS = GetGhostReplaySubsystem();
        if (GS == nullptr)
            return "";
        FString Root = GS.GetLocalGhostsRootDirectory();
        if (Root.Len() == 0)
            return "";
        FString Dir = Root.Replace("Ghosts", "RoutebookGhosts");
        return f"{Dir}/{MapName}/Run_{Id}";
    }

    void SaveRunGhost(int Id)
    {
        UGhostReplaySubsystem GS = GetGhostReplaySubsystem();
        if (GS == nullptr)
            return;
        FString Base = RunGhostBase(Id);
        if (Base.Len() == 0)
            return;
        FString Tail = f"/Run_{Id}";
        FString Dir = Base.LeftChop(Tail.Len());
        GS.EnsureDirectoryExists(Dir);
        FString Ignored = "";
        EEasyJsonCompressionFormat Fmt = GS.DetectCompressionFormatFromPath(Base + ".json.gz", Ignored);
        if (!GS.SaveReplayDataWithOptionalCompression(GS.PendingRecordingData, Base, Fmt))
            Flash("Could not save this run's ghost");
    }

    // Delete the saved ghost copies of a run that is leaving Data.Runs (both names the game may have written).
    // Our own copies only: Saved\RoutebookGhosts\<map>\Run_<id>; Inbox and the game's Ghosts folder are never touched.
    void DeleteRunGhost(int Id)
    {
        if (Id < 0)
            return;
        if (bWatching && (Id == WatchIdA || Id == WatchIdB))
            return;   // the ghost the game is playing right now
        for (int i = 0; i < Data.Runs.Num(); i++)
        {
            if (Data.Runs[i].Id == Id)
                return;   // another saved run still uses this ghost file
        }
        FString Base = RunGhostBase(Id);
        if (Base.Len() == 0)
            return;
        GhostReplayFile::DeleteFileIfExists(Base + ".gz");
        GhostReplayFile::DeleteFileIfExists(Base + ".json.gz");
    }

    // Watch one run (IdB < 0) or two runs together as ghosts in the game's ghost camera.
    // Section > 0: both start at the beginning of that section (each at its own time there).
    // V switches which ghost the camera follows. The menu comes back when the ghost ends or you leave the camera.
    int WatchIdA = -1;
    int WatchIdB = -1;
    int WatchPovIdx = 0;
    TArray<AActor> WatchGhosts;     // the two ghost actors (found once both are playing)
    AVhSplitCam SplitCam;
    FGhostReplayData WatchDataA;
    FGhostReplayData WatchDataB;
    int WatchFrameA = 0;
    int WatchFrameB = 0;
    AVhSplitCam SplitCam2;
    UTextureRenderTarget2D SplitRT2;
    bool bSwapSides = false;
    bool bLocalGhostsDone = false;   // game's saved ghosts scanned once per level
    float SplitEyeZ = 60;
    float SplitExposure = 0.25;
    UVhSplitView SplitView;
    UTextureRenderTarget2D SplitRT;
    bool bSplit = true;             // S toggles split screen while watching two
    float64 WatchSeekA = 0;
    float64 WatchSeekB = 0;
    float64 WatchStart = 0;
    float64 WatchLen = 0;
    float64 WatchAtEndSince = -1;
    bool bWatchPov = false;

    // The ghost data only keeps the duration in 0.05 s steps, but the game's files and the copies GhostView keeps carry the
    // exact time in the name (..._<ms>.json.gz). Use it when it is within a few samples of the duration (same as GhostView).
    float64 GhostTimeAt(FGhostReplayData& G, FString Path)
    {
        if (G.Metadata.RealTimeMilliseconds > 0)
            return G.Metadata.RealTimeMilliseconds / 1000.0;
        float64 Dur = G.Metadata.TotalDurationSeconds;
        int Base = Math::RoundToInt(Dur * 1000);
        for (int d = 0; d <= 80; d++)
        {
            int Up = Base + d;
            int Dn = Base - d;
            if (Path.Contains(f"_{Up}.json"))
                return Up / 1000.0;
            if (Path.Contains(f"_{Dn}.json"))
                return Dn / 1000.0;
        }
        return Dur;
    }

    // True when a ghost's level is this map. Workshop maps: the ghost says ws_<id> while the level here is called by its
    // title, so the game's own ghost slot / leaderboard key is asked for the id (same method as GhostView).
    bool GhostIsHere(UGhostReplaySubsystem GS, FString Lv)
    {
        if (Lv == MapName || Lv == MapRaw)
            return true;
        FString Slot0 = GS.GetSlotTargetLevelInternal(0);
        FString Remote = GS.GetRemoteGhostKeyForCurrentLevel();
        if (Lv.Len() > 3 && Lv.Contains("ws_") && (Slot0 == Lv || Remote.Contains(Lv)))
            return true;
        return false;
    }

    // Ghosts the game downloaded (leaderboard ghosts you loaded) live in Saved\Ghosts\Downloaded and are
    // deleted by the game later. Each one for this map is kept: copied to our folder and listed as a run
    // with outcome "Ghost" (filter "Downloaded ghosts"), with its path for the map, so Watch / Compare work.
    // Queues the ghost files not decided yet (the shared ghost index remembers them across mods and sessions).
    // The files are then imported one per tick (PumpGhostImport) so opening a menu never stalls on a map with
    // many kept ghosts.
    void ImportDownloadedGhosts()
    {
        UGhostReplaySubsystem GS = GetGhostReplaySubsystem();
        if (GS == nullptr || Data == nullptr)
            return;
        TArray<FString> Files;
        TArray<int> Tiers;
        TArray<FString> Down = GS.FindAllJsonFilesRecursive(GS.GetDownloadedGhostDirectory());
        for (int n = 0; n < Down.Num(); n++)
        {
            Files.Add(Down[n]);
            Tiers.Add(RB_TIER_DOWNLOADED);
        }
        // Plus anything dropped into Saved/RoutebookGhosts/Inbox (ghosts kept from earlier, shared by others).
        TArray<FString> Inbox = GS.FindAllJsonFilesRecursive(GS.GetLocalGhostsRootDirectory().Replace("Ghosts", "RoutebookGhosts") + "/Inbox");
        for (int n = 0; n < Inbox.Num(); n++)
        {
            Files.Add(Inbox[n]);
            Tiers.Add(RB_TIER_INBOX);
        }
        // Plus the ghosts kept in GhostView for this map (Saved/GhostView/<map>).
        TArray<FString> Kept = GS.FindAllJsonFilesRecursive(GS.GetLocalGhostsRootDirectory().Replace("Ghosts", "GhostView") + "/" + MapName);
        for (int n = 0; n < Kept.Num(); n++)
        {
            Files.Add(Kept[n]);
            Tiers.Add(RB_TIER_KEPT);
        }
        for (int f = 0; f < Files.Num(); f++)
        {
            if (GhostSeen.Contains(MapRaw + "|" + Files[f]) || GhostQueue.Contains(Files[f]))
                continue;
            int Row = MuGhostIndexFind(Files[f]);
            if (Row >= 0)
            {
                // Already looked at once: skip when it is unusable, for another map, or imported already.
                if (!MuGhostIndexKeptAt(Row) || !GhostIsHere(GS, MuGhostIndexMapAt(Row)) || GhostImported(MuGhostIndexKeyAt(Row)))
                    continue;
            }
            GhostQueue.Add(Files[f]);
            GhostQueueTiers.Add(Tiers[f]);
        }
        GhostFilesTotal = Files.Num();
    }

    bool GhostImported(FString Key)
    {
        if (Data == nullptr)
            return false;
        for (int i = 0; i < Data.Runs.Num(); i++)
        {
            if (Data.Runs[i].Src == Key)
                return true;
        }
        return false;
    }

    // One queued ghost file per call (0.01 s timer, and the open menu's tick while the game is paused).
    void PumpGhostImport()
    {
        if (GhostQueue.Num() == 0)
            return;
        UGhostReplaySubsystem GS = GetGhostReplaySubsystem();
        if (GS == nullptr || Data == nullptr)
        {
            GhostQueue.Empty();
            GhostQueueTiers.Empty();
            MuGhostIndexFlush();
            return;
        }
        FString Path = GhostQueue[0];
        int Tier = RB_TIER_DOWNLOADED;
        GhostQueue.RemoveAt(0);
        if (GhostQueueTiers.Num() > 0)
        {
            Tier = GhostQueueTiers[0];
            GhostQueueTiers.RemoveAt(0);
        }
        GhostSeen.Add(MapRaw + "|" + Path);
        ImportOneGhost(GS, Path, Tier);
        if (GhostQueue.Num() > 0)
            return;
        MuGhostIndexFlush();
        if (GhostFixed || GhostAdded > 0)
            SaveData();
        if (GhostAdded > 0)
            Flash(f"Kept {GhostAdded} downloaded ghost(s) - see Downloaded ghosts in the list");
        else if (GhostFilesTotal > 0 && !bGhostDiag && (GhostFail > 0 || GhostOther > 0 || GhostShort > 0))
        {
            bGhostDiag = true;
            Flash(f"Ghost files: {GhostFilesTotal}, unreadable {GhostFail} ({GhostFirstErr}), other map {GhostOther} ({GhostFirstOther}), too short {GhostShort}");
        }
        GhostAdded = 0;
        GhostFixed = false;
        GhostFail = 0;
        GhostOther = 0;
        GhostShort = 0;
    }

    void ImportOneGhost(UGhostReplaySubsystem GS, FString Path, int Tier)
    {
        FGhostReplayData G;
        FString Resolved = "";
        FString Err = "";
        if (!GS.LoadReplayFromFile(Path, G, Resolved, Err))
        {
            GhostFail++;
            GhostFirstErr = Err;
            return;
        }
        FString Key = G.Metadata.RunId.Len() > 0 ? G.Metadata.RunId : Path;
        float64 Dur = GhostTimeAt(G, Path);
        // Recorded in the shared index once looked at (a failed load is not marked, so it retries).
        // -1 = path-only key: no file-size API is bound in the kit (ghost files are write-once).
        MuGhostIndexMark(Path, -1, Tier, G.Metadata.LevelName, Key, G.Metadata.PlayerName, Math::RoundToInt(Dur * 1000), G.Frames.Num() >= 2);
        if (!GhostIsHere(GS, G.Metadata.LevelName))
        {
            GhostOther++;
            GhostFirstOther = G.Metadata.LevelName;
            return;
        }
        if (G.Frames.Num() < 2)
        {
            GhostShort++;
            return;
        }
        bool bHave = false;
        for (int i = 0; i < Data.Runs.Num(); i++)
        {
            if (Data.Runs[i].Outcome == "Ghost" && Data.Runs[i].Src == Key)
            {
                bHave = true;
                if (Math::Abs(Data.Runs[i].Time - Dur) > 0.0005)
                {
                    // Kept earlier with the rounded time: use the exact one now.
                    Data.Runs[i].Time = Dur;
                    if (Data.Runs[i].Splits.Num() > 0)
                        Data.Runs[i].Splits[Data.Runs[i].Splits.Num() - 1] = Dur;
                    GhostFixed = true;
                }
            }
        }
        if (bHave)
            return;
        FVhRun Run = MakeRun("Ghost", Dur);
        Run.Who = G.Metadata.PlayerName;
        Run.Src = Key;
        Run.Splits.Empty();
        Run.Splits.Add(Dur);
        for (int k = 0; k < G.Frames.Num(); k += 2)
        {
            Run.Points.Add(G.Frames[k].Location);
            Run.Times.Add(G.Frames[k].TimeSeconds);
        }
        FString Base = RunGhostBase(Run.Id);
        FString Tail = f"/Run_{Run.Id}";
        GS.EnsureDirectoryExists(Base.LeftChop(Tail.Len()));
        FString Ignored = "";
        EEasyJsonCompressionFormat Fmt = GS.DetectCompressionFormatFromPath(Base + ".json.gz", Ignored);
        if (!GS.SaveReplayDataWithOptionalCompression(G, Base, Fmt))
            return;
        Data.Runs.Add(Run);
        // Summary only: the path stays in the ghost file. Gate splits are kept so golds, compare and watch work as before.
        int NewIdx = Data.Runs.Num() - 1;
        Data.Runs[NewIdx].Splits = MatchRun(NewIdx, Data.Active);
        Data.Runs[NewIdx].Points.Empty();
        Data.Runs[NewIdx].Times.Empty();
        GhostAdded++;
    }


    // The game's own saved ghosts for this map (your PB ghosts, Saved/Ghosts/<map>/Normal; it keeps a few
    // older ones). Read only: each is copied into our folder. A ghost whose time matches one of your recorded
    // runs is attached to that run (so old PBs become watchable); one with no matching run is listed as a ghost.
    void ImportLocalGhosts()
    {
        UGhostReplaySubsystem GS = GetGhostReplaySubsystem();
        if (GS == nullptr || Data == nullptr || bLocalGhostsDone)
            return;
        bLocalGhostsDone = true;
        TArray<FString> Files = GS.FindAllJsonFilesRecursive(GS.GetLocalGhostsRootDirectory() + "/" + MapName);
        FString SlotLevel = GS.GetSlotTargetLevelInternal(0);
        if (SlotLevel.Len() > 3 && SlotLevel != MapName && SlotLevel != MapRaw)
        {
            TArray<FString> SlotFiles = GS.FindAllJsonFilesRecursive(GS.GetLocalGhostsRootDirectory() + "/" + SlotLevel);
            for (int n = 0; n < SlotFiles.Num(); n++)
                Files.Add(SlotFiles[n]);
        }
        if (MapRaw != MapName && MapRaw.Len() > 0)
        {
            TArray<FString> RawFiles = GS.FindAllJsonFilesRecursive(GS.GetLocalGhostsRootDirectory() + "/" + MapRaw);
            for (int n = 0; n < RawFiles.Num(); n++)
                Files.Add(RawFiles[n]);
        }
        int Attached = 0;
        int Added = 0;
        for (int f = 0; f < Files.Num(); f++)
        {
            FString Key = "local:" + Files[f];
            int Have = -1;
            for (int i = 0; i < Data.Runs.Num(); i++)
            {
                if (Data.Runs[i].Src == Key)
                    Have = i;
            }
            if (Have >= 0 && Data.Runs[Have].Outcome != "Ghost")
                continue;
            FGhostReplayData G;
            FString Resolved = "";
            FString Err = "";
            if (!GS.LoadReplayFromFile(Files[f], G, Resolved, Err) || G.Frames.Num() < 2)
                continue;
            float64 Dur = GhostTimeAt(G, Files[f]);
            // The file's times can differ slightly from the level timer: try each of them.
            float64 DurReal = G.Metadata.RealTimeMilliseconds / 1000.0;
            float64 DurTotal = G.Metadata.TotalDurationSeconds;
            float64 DurLast = G.Frames[G.Frames.Num() - 1].TimeSeconds;
            int Match = -1;
            float64 BestD = 0.02;
            for (int i = 0; i < Data.Runs.Num(); i++)
            {
                if (Data.Runs[i].Outcome != "Completed" || Data.Runs[i].Src != "")
                    continue;
                float64 T = Data.Runs[i].Time;
                float64 D = Math::Min(Math::Abs(T - DurReal), Math::Min(Math::Abs(T - DurTotal), Math::Abs(T - DurLast)));
                if (D < BestD)
                {
                    BestD = D;
                    Match = i;
                }
            }
            if (Have >= 0 && Match < 0)
                continue;
            FString Ignored = "";
            EEasyJsonCompressionFormat Fmt = GS.DetectCompressionFormatFromPath(Files[f], Ignored);
            if (Match >= 0)
            {
                FString Base = RunGhostBase(Data.Runs[Match].Id);
                FString Tail = f"/Run_{Data.Runs[Match].Id}";
                GS.EnsureDirectoryExists(Base.LeftChop(Tail.Len()));
                if (GS.SaveReplayDataWithOptionalCompression(G, Base, Fmt))
                {
                    Data.Runs[Match].Src = Key;
                    Attached++;
                    if (Have >= 0)
                    {
                        int GoneId = Data.Runs[Have].Id;
                        Data.Runs.RemoveAt(Have);   // listed as a separate ghost before: now on its run
                        DeleteRunGhost(GoneId);
                    }
                }
                continue;
            }
            FVhRun Run = MakeRun("Ghost", Dur);
            Run.Who = "Your saved ghost";
            Run.Src = Key;
            Run.Splits.Empty();
            Run.Splits.Add(Dur);
            for (int k = 0; k < G.Frames.Num(); k += 2)
            {
                Run.Points.Add(G.Frames[k].Location);
                Run.Times.Add(G.Frames[k].TimeSeconds);
            }
            FString Base2 = RunGhostBase(Run.Id);
            FString Tail2 = f"/Run_{Run.Id}";
            GS.EnsureDirectoryExists(Base2.LeftChop(Tail2.Len()));
            if (!GS.SaveReplayDataWithOptionalCompression(G, Base2, Fmt))
                continue;
            Data.Runs.Add(Run);
            // Summary only: the path stays in the ghost file; gate splits are kept for golds and compare.
            int NewIdx = Data.Runs.Num() - 1;
            Data.Runs[NewIdx].Splits = MatchRun(NewIdx, Data.Active);
            Data.Runs[NewIdx].Points.Empty();
            Data.Runs[NewIdx].Times.Empty();
            Added++;
        }
        if (Attached + Added > 0)
        {
            SaveData();
            Flash(f"Game ghosts: {Attached} attached to your runs, {Added} added (Downloaded ghosts filter)");
        }
    }

    // Button text: "Watch ghost(s)" from the start, or "from S3" when a later section is selected.
    FString WatchLabel(bool bTwo)
    {
        FString What = bTwo ? "Watch together" : "Watch ghost";
        if (SelSection <= 0)
            return What;
        int S = SelSection + 1;
        return bTwo ? f"Watch both from S{S}" : f"Watch from S{S}";
    }

    void WatchGhost()
    {
        int Sel = SelectedRunIndex();
        if (Sel < 0 || (Data.Runs[Sel].Outcome != "Completed" && Data.Runs[Sel].Outcome != "Ghost"))
        {
            Flash("Select a completed run or a downloaded ghost first");
            return;
        }
        StartWatch(Data.Runs[Sel].Id, -1, SelSection);
    }

    float64 RunLen(int Idx)
    {
        int N = Data.Runs[Idx].Splits.Num();
        return N > 0 ? Data.Runs[Idx].Splits[N - 1] : 60.0;
    }

    // Time in run Idx at the start of section S (0 = the start line).
    float64 WatchSectionAt(int Idx, int S)
    {
        if (S <= 0 || S - 1 >= Data.Runs[Idx].Splits.Num())
            return 0;
        float64 T = Data.Runs[Idx].Splits[S - 1];
        return T > 0 ? T : 0;
    }

    void StartWatch(int IdA, int IdB, int Section)
    {
        UGhostReplaySubsystem GS = GetGhostReplaySubsystem();
        int IdxA = RunIndexById(IdA);
        if (GS == nullptr || IdxA < 0)
            return;
        // Slot 0 is the ghost the game normally shows (your PB): the watched run takes its place.
        if (!GS.ForceLoadGhostSlot(RunGhostBase(IdA) + ".gz", "", 0) && !GS.ForceLoadGhostSlot(RunGhostBase(IdA) + ".json.gz", "", 0))
        {
            Flash(f"No ghost saved for run #{IdA} (only runs finished with 3.8 or later have one)");
            return;
        }
        int IdxB = IdB >= 0 ? RunIndexById(IdB) : -1;
        // Second run: the game only plays one watched ghost, so we read B's recording and move our own
        // camera along it (right half of the screen), in step with A's playback clock.
        if (IdxB >= 0 && (!LoadGhostData(RunGhostBase(IdB), WatchDataB) || !LoadGhostData(RunGhostBase(IdA), WatchDataA)))
        {
            Flash(f"Run #{IdB} has no ghost - watching #{IdA} alone");
            IdxB = -1;
        }
        WatchIdA = IdA;
        WatchIdB = IdxB >= 0 ? IdB : -1;
        WatchSeekA = WatchSectionAt(IdxA, Section);
        WatchSeekB = IdxB >= 0 ? WatchSectionAt(IdxB, Section) : 0;
        WatchLen = RunLen(IdxA) - WatchSeekA;
        if (IdxB >= 0)
            WatchLen = Math::Max(WatchLen, RunLen(IdxB) - WatchSeekB);
        WatchStart = Gameplay::GetRealTimeSeconds();
        WatchEnd = WatchStart + WatchLen + 8.0;
        WatchAtEndSince = -1;
        WatchPovIdx = 0;
        bWatchPov = false;
        bWatching = true;
        SetMenu(false);
        FString From = Section > 0 ? f" from S{Section + 1}" : "";
        if (WatchIdB >= 0)
            Flash(f"Watching #{IdA} and #{IdB}{From}  -  V switch view, F6 stop");
        else
            Flash(f"Watching run #{IdA}{From}  -  F6 stop");
    }

    // ======================================================================= ghost showcase (F5)
    // A small window listing every run with a ghost. Click one = A (blue), another = B (gold), click again
    // to unpick. "Load into world" plays them as ghost bodies in the level (A through the game's own ghost,
    // B as a copy of that ghost moved along B's recording). "Watch split" opens the split screen; when it
    // ends the window comes back. Temporary: only for showing the feature off.
    UVhShowcase Show;
    bool bShowOpen = false;
    bool bShowWatch = false;
    bool bShowCursor = false;
    int ShowTop = 0;
    int ShowA = -1;
    int ShowB = -1;
    TArray<int> ShowList;           // run ids, newest first
    bool bBodies = false;
    AActor BodyB;
    FGhostReplayData BodyDataB;
    int BodyFrameB = 0;
    float64 BodyT0 = 0;
    float64 BodyLen = 0;
    bool bBodyStarted = false;

    void ShowcaseTick(float64 Now)
    {
        APlayerController PC = Gameplay::GetPlayerController(0);
        if (PC == nullptr)
            return;
        if (bBodies)
            BodiesTick(Now);
        if (bWatching || bMenuOpen)
            return;
        bool bShiftS = PC.IsInputKeyDown(EKeys::LeftShift) || PC.IsInputKeyDown(EKeys::RightShift);
        if (PollKey(PC, KeyOf(Settings.KeyShow), 32, false) && bShiftS)   // Shift+F5 by default (plain F5 is GhostView)
        {
            SetShowcase(!bShowOpen);
            return;
        }
        if (!bShowOpen || Show == nullptr)
            return;
        if (PollKey(PC, EKeys::Escape, 34, false))
        {
            SetShowcase(false);
            return;
        }
        int Wheel = WheelDir(PC);
        if (Wheel != 0)
            ShowTop = Math::Clamp(ShowTop + Wheel * 3, 0, Math::Max(0, ShowList.Num() - VHS_ROWS));
        FVector2D VS = WidgetLayout::GetViewportSize();
        float64 Sc = WidgetLayout::GetViewportScale();
        if (Sc <= 0.01)
            Sc = 1.0;
        FVector2D M = WidgetLayout::GetMousePositionOnViewport();
        float64 X = M.X - (VS.X / Sc - VHS_W) * 0.5;
        float64 Y = M.Y - (VS.Y / Sc - VHS_H) * 0.5;
        int Row = -1;
        if (X > 16 && X < VHS_W - 16 && Y >= 84 && Y < 84 + VHS_ROWS * 26)
            Row = Math::FloorToInt((Y - 84) / 26.0);
        int Btn = -1;
        if (Y >= 520 && Y <= 560)
        {
            for (int b = 0; b < 4; b++)
            {
                if (X >= 20 + b * 172 && X <= 180 + b * 172)
                    Btn = b;
            }
        }
        UCanvasPanelSlot HS = Cast<UCanvasPanelSlot>(Show.SHover.Slot);
        if (Row >= 0 && ShowTop + Row < ShowList.Num())
        {
            Show.SHover.SetVisibility(ESlateVisibility::HitTestInvisible);
            HS.SetPosition(FVector2D(16, 83 + Row * 26));
        }
        else
            Show.SHover.SetVisibility(ESlateVisibility::Collapsed);
        if (PollKey(PC, EKeys::LeftMouseButton, 33, false))
        {
            if (Row >= 0 && ShowTop + Row < ShowList.Num())
                ShowPick(ShowList[ShowTop + Row]);
            else if (Btn == 0)
                LoadBodies();
            else if (Btn == 1)
                ShowSplit();
            else if (Btn == 2)
            {
                ClearBodies();
                ShowA = -1;
                ShowB = -1;
            }
            else if (Btn == 3)
            {
                SetShowcase(false);
                return;
            }
        }
        RefreshShowcase();
    }

    void SetShowcase(bool bOpen)
    {
        APlayerController PC = Gameplay::GetPlayerController(0);
        if (bOpen && Show == nullptr)
        {
            Show = Cast<UVhShowcase>(WidgetBlueprint::CreateWidget(TSubclassOf<UUserWidget>(UVhShowcase::StaticClass()), PC));
            if (Show == nullptr)
                return;
            Show.BuildShowcase();
            Show.AddToViewport(70);
        }
        bShowOpen = bOpen;
        if (bOpen)
        {
            ImportDownloadedGhosts();
            ImportLocalGhosts();
            ShowList.Empty();
            for (int i = Data.Runs.Num() - 1; i >= 0; i--)
            {
                if (Data.Runs[i].Outcome == "Completed" || Data.Runs[i].Outcome == "Ghost")
                    ShowList.Add(Data.Runs[i].Id);
            }
            ShowTop = 0;
            RefreshShowcase();
        }
        if (Show != nullptr)
            Show.SetVisibility(bOpen ? ESlateVisibility::HitTestInvisible : ESlateVisibility::Collapsed);
        if (PC != nullptr)
        {
            if (bOpen && !PC.bShowMouseCursor)
            {
                PC.bShowMouseCursor = true;
                bShowCursor = true;
                Widget::SetInputMode_GameAndUIEx(PC);
            }
            else if (!bOpen && bShowCursor)
            {
                PC.bShowMouseCursor = false;
                bShowCursor = false;
                Widget::SetInputMode_GameOnly(PC);
            }
        }
    }

    void ShowPick(int Id)
    {
        if (ShowA == Id)
        {
            ShowA = ShowB;
            ShowB = -1;
        }
        else if (ShowB == Id)
            ShowB = -1;
        else if (ShowA < 0)
            ShowA = Id;
        else
            ShowB = Id;
    }

    void RefreshShowcase()
    {
        if (Show == nullptr)
            return;
        int N = ShowList.Num();
        Show.SetLine(Show.SSub, f"{N} runs with a ghost.   Click one = A (blue), another = B (gold), click again to unpick.", VhrGrey());
        FLinearColor CA = FLinearColor(0.56, 0.85, 1.0, 1);
        FLinearColor CB = FLinearColor(1.0, 0.72, 0.15, 1);
        for (int i = 0; i < VHS_ROWS; i++)
        {
            int k = ShowTop + i;
            if (k >= N)
            {
                Show.SetLine(Show.SRows[i], "", VhrWhite());
                continue;
            }
            int Id = ShowList[k];
            int Idx = RunIndexById(Id);
            FString Mark = Id == ShowA ? "A" : (Id == ShowB ? "B" : " ");
            FString Who = Data.Runs[Idx].Who.Len() > 0 ? Data.Runs[Idx].Who : "You";
            FString T = TimeText(Data.Runs[Idx].Time);
            FLinearColor C = Id == ShowA ? CA : (Id == ShowB ? CB : VhrWhite());
            Show.SetLine(Show.SRows[i], f"[{Mark}]   #{Id}   {T}   {Who}", C);
        }
        bool bAny = ShowA >= 0;
        bool bTwo = ShowA >= 0 && ShowB >= 0;
        Show.SetLine(Show.SBtn[0], bBodies ? "Reload bodies" : "Load into world", bAny ? VhrWhite() : VhrGrey());
        Show.SetLine(Show.SBtn[1], bTwo ? "Watch split" : "Watch ghost", bAny ? VhrWhite() : VhrGrey());
        Show.SetLine(Show.SBtn[2], "Clear", VhrWhite());
        Show.SetLine(Show.SBtn[3], "Close (F5)", VhrWhite());
        FString State = bBodies ? "Bodies in the world: playing on a loop.   " : "";
        Show.SetLine(Show.SFoot, State + "Wheel scrolls.   F5 hides / shows this window (bodies keep playing).", VhrGrey());
    }

    // A plays as the game's own ghost (slot 0); B is a copy of that ghost actor we move along B's recording.
    void LoadBodies()
    {
        if (ShowA < 0)
        {
            Flash("Pick a ghost first");
            return;
        }
        ClearBodies();
        UGhostReplaySubsystem GS = GetGhostReplaySubsystem();
        if (GS == nullptr)
            return;
        if (!GS.ForceLoadGhostSlot(RunGhostBase(ShowA) + ".gz", "", 0) && !GS.ForceLoadGhostSlot(RunGhostBase(ShowA) + ".json.gz", "", 0))
        {
            Flash(f"No ghost file for run #{ShowA}");
            return;
        }
        BodyDataB.Frames.Empty();
        if (ShowB >= 0 && !LoadGhostData(RunGhostBase(ShowB), BodyDataB))
            Flash(f"No ghost file for run #{ShowB} - only A loaded");
        int IdxA = RunIndexById(ShowA);
        BodyLen = RunLen(IdxA);
        if (BodyDataB.Frames.Num() >= 2)
            BodyLen = Math::Max(BodyLen, BodyDataB.Frames[BodyDataB.Frames.Num() - 1].TimeSeconds);
        bBodies = true;
        bBodyStarted = false;
        BodyT0 = Gameplay::GetRealTimeSeconds();
        BodyFrameB = 0;
        Flash("Ghosts loaded into the world");
    }

    void BodiesTick(float64 Now)
    {
        UGhostReplaySubsystem GS = GetGhostReplaySubsystem();
        if (GS == nullptr)
            return;
        if (!bBodyStarted)
        {
            if (Now - BodyT0 < 0.4)
                return;
            GS.RestartAllReplays(true);
            bBodyStarted = true;
            BodyT0 = Now;
            BodyFrameB = 0;
            return;
        }
        float64 T = Now - BodyT0;
        if (T > BodyLen + 2.0)
        {
            GS.RestartAllReplays(true);
            BodyT0 = Now;
            BodyFrameB = 0;
            T = 0;
        }
        if (BodyDataB.Frames.Num() < 2)
            return;
        if (BodyB == nullptr)
        {
            WatchGhosts.Empty();
            FindWatchGhosts();
            if (WatchGhosts.Num() == 0)
                return;
            BodyB = SpawnActor(WatchGhosts[0].GetClass(), WatchGhosts[0].GetActorLocation(), WatchGhosts[0].GetActorRotation());
            if (BodyB == nullptr)
            {
                Flash("Could not make a second ghost body");
                BodyDataB.Frames.Empty();
                return;
            }
        }
        FVector Loc;
        FRotator Rot;
        if (!FrameAt(BodyDataB, BodyFrameB, T, Loc, Rot))
            return;
        FHitResult Hit;
        BodyB.SetActorLocationAndRotation(Loc, FRotator(0, Rot.Yaw, 0), false, Hit, true);
    }

    void ClearBodies()
    {
        if (BodyB != nullptr)
            BodyB.DestroyActor();
        BodyB = nullptr;
        bBodies = false;
    }

    void ShowSplit()
    {
        if (ShowA < 0)
        {
            Flash("Pick a ghost first");
            return;
        }
        ClearBodies();
        SetShowcase(false);
        bShowWatch = true;
        StartWatch(ShowA, ShowB, 0);
        if (!bWatching)
        {
            bShowWatch = false;
            SetShowcase(true);
        }
    }

    void StopWatchCamera()
    {
        StopSplit();
        UNewVholumeGameInstance GI = Cast<UNewVholumeGameInstance>(Gameplay::GetGameInstance());
        if (GI != nullptr && GI.IsInGhostReplayPOV())
            GI.StopGhostPOV(false);
        bWatchPov = false;
    }

    // Ghost actors in the level (the game's AGhostReplayCharacter), by class name.
    void FindWatchGhosts()
    {
        if (WatchGhosts.Num() >= 2 && WatchGhosts[0] != nullptr && WatchGhosts[1] != nullptr)
            return;
        WatchGhosts.Empty();
        TArray<AActor> Actors;
        GetAllActorsOfClass(AActor::StaticClass(), Actors);
        for (int i = 0; i < Actors.Num(); i++)
        {
            if (Actors[i] != nullptr && Actors[i].GetClass().GetName().ToString().Contains("Ghost") && Cast<ANewParkourCharacter>(Actors[i]) != nullptr)
                WatchGhosts.Add(Actors[i]);
        }
    }

    // Split screen: both halves are our own cameras moved along each run's recording, on the clock of the
    // game's ghost camera (which keeps running underneath for its timeline, pause and rewind keys).
    // Left = run A (blue label), right = run B (gold label); V swaps sides. Ghost bodies and the player are
    // hidden from both cameras so nothing floats in front of the view.
    void SplitTick()
    {
        UNewVholumeGameInstance GI = Cast<UNewVholumeGameInstance>(Gameplay::GetGameInstance());
        if (GI == nullptr)
            return;
        float64 TA = GI.GetGhostPOVCurrentTime();
        float64 TB = TA - WatchSeekA + WatchSeekB;
        FVector LocA;
        FRotator RotA;
        FVector LocB;
        FRotator RotB;
        if (!FrameAt(WatchDataA, WatchFrameA, TA, LocA, RotA) || !FrameAt(WatchDataB, WatchFrameB, TB, LocB, RotB))
            return;
        if (SplitCam == nullptr)
        {
            SplitRT = Rendering::CreateRenderTarget2D(960, 1080);
            SplitRT2 = Rendering::CreateRenderTarget2D(960, 1080);
            SplitCam = Cast<AVhSplitCam>(SpawnActor(AVhSplitCam::StaticClass(), LocA, RotA));
            SplitCam2 = Cast<AVhSplitCam>(SpawnActor(AVhSplitCam::StaticClass(), LocB, RotB));
            if (SplitCam == nullptr || SplitCam2 == nullptr || SplitRT == nullptr || SplitRT2 == nullptr)
                return;
            SplitCam.Cap.TextureTarget = SplitRT;
            SplitCam2.Cap.TextureTarget = SplitRT2;
            SplitCam.Cap.FOVAngle = 80;
            SplitCam2.Cap.FOVAngle = 80;
            // Finished picture (tone mapped, like the screen) instead of raw HDR with see-through alpha.
            SplitCam.Cap.CaptureSource = ESceneCaptureSource::SCS_FinalColorLDR;
            SplitCam2.Cap.CaptureSource = ESceneCaptureSource::SCS_FinalColorLDR;
            LookLikeGhostView(SplitCam);
            LookLikeGhostView(SplitCam2);
            APlayerController PC = Gameplay::GetPlayerController(0);
            SplitView = Cast<UVhSplitView>(WidgetBlueprint::CreateWidget(TSubclassOf<UUserWidget>(UVhSplitView::StaticClass()), PC));
            SplitView.Build(SplitRT, SplitRT2);
            SplitView.AddToViewport(-10);   // under the game's HUD and our split times
        }
        HideFromSplit(SplitCam);
        HideFromSplit(SplitCam2);
        FHitResult Hit;
        FVector Eye = FVector(0, 0, SplitEyeZ);
        SplitCam.SetActorLocationAndRotation((bSwapSides ? LocB : LocA) + Eye, bSwapSides ? RotB : RotA, false, Hit, false);
        SplitCam2.SetActorLocationAndRotation((bSwapSides ? LocA : LocB) + Eye, bSwapSides ? RotA : RotB, false, Hit, false);
        FString SA = TimeText(TA - WatchSeekA);
        FString SB = TimeText(TB - WatchSeekB);
        FString La = WatchLabelFor(WatchIdA) + "\n" + SA;
        FString Lb = WatchLabelFor(WatchIdB) + "\n" + SB;
        FLinearColor CA = FLinearColor(0.56, 0.85, 1.0, 1);
        FLinearColor CB = FLinearColor(1.0, 0.72, 0.15, 1);
        if (bSwapSides)
            SplitView.SetLabels(Lb, CB, La, CA);
        else
            SplitView.SetLabels(La, CA, Lb, CB);
    }

    // Same look on both halves: normal colours, one fixed brightness (per-camera auto exposure made the sides differ).
    void LookLikeGhostView(AVhSplitCam C)
    {
        C.Cap.PostProcessSettings.bOverride_AutoExposureMinBrightness = true;
        C.Cap.PostProcessSettings.bOverride_AutoExposureMaxBrightness = true;
        // Lower target brightness = brighter picture; same value on both halves so they match.
        C.Cap.PostProcessSettings.AutoExposureMinBrightness = SplitExposure;
        C.Cap.PostProcessSettings.AutoExposureMaxBrightness = SplitExposure;
        C.Cap.PostProcessBlendWeight = 1.0;
    }

    // "#2413  Destiny  0:34.350": whose run it is and its final time (top of each half).
    FString WatchLabelFor(int Id)
    {
        int Idx = RunIndexById(Id);
        if (Idx < 0)
            return f"#{Id}";
        FString Who = Data.Runs[Idx].Who.Len() > 0 ? Data.Runs[Idx].Who : "You";
        FString T = TimeText(Data.Runs[Idx].Time);
        return f"#{Id}   {Who}   {T}";
    }

    void HideFromSplit(AVhSplitCam C)
    {
        WatchGhosts.Empty();
        FindWatchGhosts();
        C.Cap.HiddenActors.Empty();
        for (int g = 0; g < WatchGhosts.Num(); g++)
            C.Cap.HiddenActors.Add(WatchGhosts[g]);
        if (Gameplay::GetPlayerPawn(0) != nullptr)
            C.Cap.HiddenActors.Add(Gameplay::GetPlayerPawn(0));
    }

    bool LoadGhostData(FString Base, FGhostReplayData& Out)
    {
        UGhostReplaySubsystem GS = GetGhostReplaySubsystem();
        Out.Frames.Empty();
        if (GS == nullptr || Base.Len() == 0)
            return false;
        FString Resolved = "";
        FString Err = "";
        if (!GS.LoadReplayFromFile(Base + ".gz", Out, Resolved, Err))
            GS.LoadReplayFromFile(Base + ".json.gz", Out, Resolved, Err);
        return Out.Frames.Num() >= 2;
    }

    // A ghost run stores no path in the slot: its recording is Run_<id>.gz, read only when the run is drawn or used.
    // The loaded path lives in the run only in memory; SaveData strips ghost paths so it is never written back.
    void EnsureGhostPath(int Idx)
    {
        if (Data == nullptr || Idx < 0 || Idx >= Data.Runs.Num() || Data.Runs[Idx].Outcome != "Ghost" || Data.Runs[Idx].Points.Num() > 1)
            return;
        int Id = Data.Runs[Idx].Id;
        if (GhostNoFile.Contains(Id))
            return;
        FGhostReplayData G;
        if (!LoadGhostData(RunGhostBase(Id), G))
        {
            GhostNoFile.Add(Id);
            return;
        }
        // Same sampling the import used: every 2nd frame.
        Data.Runs[Idx].Points.Empty();
        Data.Runs[Idx].Times.Empty();
        for (int k = 0; k < G.Frames.Num(); k += 2)
        {
            Data.Runs[Idx].Points.Add(G.Frames[k].Location);
            Data.Runs[Idx].Times.Add(G.Frames[k].TimeSeconds);
        }
        if (Data.Runs[Idx].Points.Num() < 2)
        {
            Data.Runs[Idx].Points.Empty();
            Data.Runs[Idx].Times.Empty();
            GhostNoFile.Add(Id);
        }
    }

    // Position / view at time T (seconds into that recording), interpolated between frames.
    bool FrameAt(FGhostReplayData& D, int& Idx, float64 T, FVector& Loc, FRotator& Rot)
    {
        int N = D.Frames.Num();
        if (N < 2)
            return false;
        if (Idx >= N - 1 || D.Frames[Idx].TimeSeconds > T)
            Idx = 0;
        while (Idx < N - 2 && D.Frames[Idx + 1].TimeSeconds <= T)
            Idx++;
        FGhostFrameSample F0 = D.Frames[Idx];
        FGhostFrameSample F1 = D.Frames[Idx + 1];
        float64 Span = F1.TimeSeconds - F0.TimeSeconds;
        float64 A = Span > 0 ? Math::Clamp((T - F0.TimeSeconds) / Span, 0.0, 1.0) : 0.0;
        Loc = F0.Location + (F1.Location - F0.Location) * A;
        float64 DY = F1.Rotation.Yaw - F0.Rotation.Yaw;
        if (DY > 180) DY -= 360;
        if (DY < -180) DY += 360;
        float64 DP = F1.Rotation.Pitch - F0.Rotation.Pitch;
        if (DP > 180) DP -= 360;
        if (DP < -180) DP += 360;
        Rot = FRotator(F0.Rotation.Pitch + DP * A, F0.Rotation.Yaw + DY * A, 0);
        return true;
    }

    void StopSplit()
    {
        if (SplitView != nullptr)
        {
            SplitView.RemoveFromParent();
            SplitView = nullptr;
        }
        if (SplitCam != nullptr)
            SplitCam.DestroyActor();
        if (SplitCam2 != nullptr)
            SplitCam2.DestroyActor();
        SplitCam = nullptr;
        SplitCam2 = nullptr;
    }

    void EndWatch()
    {
        bWatching = false;
        StopWatchCamera();
        if (bShowWatch)
        {
            bShowWatch = false;
            SetShowcase(true);
            return;
        }
        SetMenu(true);
    }

    void WatchTick(float64 Now)
    {
        if (!bWatching)
            return;
        if (bMenuOpen)
        {
            // Opened by hand (F6): stop watching, stay in the menu.
            bWatching = false;
            StopWatchCamera();
            return;
        }
        UNewVholumeGameInstance GI = Cast<UNewVholumeGameInstance>(Gameplay::GetGameInstance());
        UGhostReplaySubsystem GS = GetGhostReplaySubsystem();
        if (GI == nullptr || GS == nullptr)
            return;
        // The ghost files load in the background; once there, start them and look through ghost A's eyes.
        if (!bWatchPov)
        {
            if (Now - WatchStart < 0.4)
                return;
            GS.RestartAllReplays(true);
            GI.GhostSeePOV(0);
            if (GI.IsInGhostReplayPOV())
            {
                bWatchPov = true;
                if (WatchSeekA > 0)
                    GI.GhostSeekPOVToTime(WatchSeekA);
                WatchEnd = Now + WatchLen + 8.0;
                bSwapSides = false;
                if (WatchIdB >= 0)
                    Flash("Split screen: blue = first run, gold = second   V swap sides   S split on/off   F6 stop");
            }
            else if (Now - WatchStart > 5.0)
            {
                Flash("Could not switch to the ghost camera");
                EndWatch();
            }
            return;
        }
        // Left the ghost camera (Esc): back to the list.
        if (!GI.IsInGhostReplayPOV())
        {
            EndWatch();
            return;
        }
        APlayerController PC = Gameplay::GetPlayerController(0);
        if (PC != nullptr && PollKey(PC, EKeys::V, 26, false) && WatchIdB >= 0)
        {
            bSwapSides = !bSwapSides;
        }
        if (PC != nullptr && PollKey(PC, EKeys::S, 27, false) && WatchIdB >= 0)
        {
            bSplit = !bSplit;
            if (!bSplit)
                StopSplit();
        }
        if (WatchIdB >= 0 && bSplit)
            SplitTick();
        // Ended: the followed ghost sat at its end for a moment (rewinding with the game's keys still works).
        float64 Total = GI.GetGhostPOVTotalDuration();
        bool bAtEnd = Total > 0 && GI.GetGhostPOVCurrentTime() >= Total - 0.05;
        if (!bAtEnd)
            WatchAtEndSince = -1;
        else if (WatchAtEndSince < 0)
            WatchAtEndSince = Now;
        if ((WatchAtEndSince >= 0 && Now - WatchAtEndSince > 1.5) || Now >= WatchEnd + 120.0)
            EndWatch();
    }

    void ReplayEntry()
    {
        int Sel = SelectedRunIndex();
        EnsureGhostPath(Sel);
        if (Sel < 0 || Data.Runs[Sel].Points.Num() < 2)
        {
            Flash("Select a run with a stored path (*) first");
            return;
        }
        int Other = ReplayOther(Sel);
        if (Other < 0)
        {
            PickBaseId = Data.Runs[Sel].Id;
            PickIntent = 2;
            bPickCompare = true;
            Flash("Replay races two runs: click the run to race against");
            return;
        }
        ViewAId = Data.Runs[Sel].Id;
        ViewBId = Data.Runs[Other].Id;
        View = 2;
        bReplay = false;
        ToggleReplay();
    }

    void RouteEntry()
    {
        int Sel = SelectedRunIndex();
        if (Sel < 0 || Data.Runs[Sel].Outcome != "Completed" || Data.Runs[Sel].Points.Num() < 2)
        {
            Flash("Select a completed run with a path (*) first");
            return;
        }
        PreviewRunId = Data.Runs[Sel].Id;
        View = 3;
    }

    TArray<FVector> PreviewCut(int RunIdx)
    {
        TArray<FVector> G;
        int N = Data.Runs[RunIdx].Points.Num();
        if (N < 2)
            return G;
        TArray<float64> Dist;
        Dist.Add(0);
        for (int i = 1; i < N; i++)
            Dist.Add(Dist[i - 1] + (Data.Runs[RunIdx].Points[i] - Data.Runs[RunIdx].Points[i - 1]).Size());
        float64 Total = Dist[N - 1];
        int C = 1;
        for (int n = 1; n <= 9; n++)
        {
            float64 Target = Total * n / 10.0;
            while (C < N - 1 && Dist[C] < Target)
                C++;
            float64 Span = Dist[C] - Dist[C - 1];
            float64 F = Span > 0 ? (Target - Dist[C - 1]) / Span : 0;
            G.Add(Data.Runs[RunIdx].Points[C - 1] + (Data.Runs[RunIdx].Points[C] - Data.Runs[RunIdx].Points[C - 1]) * F);
        }
        return G;
    }

    // Buttons inside a window.
    void ViewButton(int B)
    {
        if (View == 1)
        {
            if (B == 0)
            {
                View = 2;
                bReplay = false;
                ToggleReplay();
            }
            if (B == 1)
                StartWatch(ViewAId, ViewBId, SelSection);
            if (B == 2)
            {
                PickBaseId = ViewAId;
                PickIntent = 1;
                bPickCompare = true;
                View = 0;
                Flash("Click the run to compare with");
            }
            if (B == 3)
                CloseView();
        }
        else if (View == 2)
        {
            if (B == 0) ToggleReplay();
            if (B == 1) ReplaySlower();
            if (B == 2) ReplayFaster();
            if (B == 3)
            {
                bReplay = false;
                ToggleReplay();
            }
            if (B == 4)
            {
                bReplay = false;
                View = 1;
            }
            if (B == 5)
            {
                bReplay = false;
                StartWatch(ViewAId, ViewBId, SelSection);
            }
            if (B == 6)
                CloseView();
        }
        else if (View == 3)
        {
            if (B == 0)
            {
                int Idx = RunIndexById(PreviewRunId);
                CloseView();
                NewRouteFromRun(Idx);
            }
            if (B == 1)
                CloseView();
        }
    }

    void ViewClick(float64 X, int Row)
    {
        int Sections = Data.Routes[Data.Active].Gates.Num() + 1;
        if (View == 1 && X < VHR_RIGHT_X - 30 && Row >= 3 && Row < 3 + Sections)
            SelSection = Row - 3;
        else if (View == 2 && X >= VHR_RIGHT_X - 10 && Row >= 6 && Row < 6 + Sections)
        {
            SelSection = Row - 6;
            bReplay = false;
            ToggleReplay();
        }
    }

    void PageView(FLinearColor Accent)
    {
        int A = Data.Active;
        int Sections = Data.Routes[A].Gates.Num() + 1;
        bUsePreview = false;
        if (View == 3)
        {
            int Idx = RunIndexById(PreviewRunId);
            if (Idx < 0)
            {
                CloseView();
                return;
            }
            PreviewGates = PreviewCut(Idx);
            bUsePreview = true;
            int Id = Data.Runs[Idx].Id;
            FString T = TimeText(Data.Runs[Idx].Time);
            FString NextName = NextRouteName();
            Menu.SetLine(Menu.Left[0], f"NEW ROUTE FROM RUN #{Id}   {T}", Accent);
            Menu.SetLine(Menu.Left[1], "The map shows the run and the checkpoints that would be placed.", VhrGrey());
            DrawAllPlot(Idx, -1, 920, 640, Accent);
            Menu.SetLine(Menu.Right[0], "WHAT HAPPENS", Accent);
            Menu.SetLine(Menu.Right[2], f"A new route called {NextName} is made.", VhrWhite());
            Menu.SetLine(Menu.Right[3], "9 checkpoints are spaced evenly along this run.", VhrWhite());
            Menu.SetLine(Menu.Right[4], "That makes 10 sections, each timed.", VhrWhite());
            Menu.SetLine(Menu.Right[5], "The route becomes the active one.", VhrWhite());
            Menu.SetLine(Menu.Right[7], "Your other routes and runs are not touched.", VhrGrey());
            Menu.SetLine(Menu.Right[9], "Create route to confirm, Back to cancel.", VhrGrey());
            Menu.SetLine(Menu.Footer, "Enter creates the route    Backspace goes back", VhrGrey());
            return;
        }
        int Ia = RunIndexById(ViewAId);
        int Ib = RunIndexById(ViewBId);
        if (Ia < 0 || Ib < 0)
        {
            CloseView();
            return;
        }
        EnsureGhostPath(Ia);
        EnsureGhostPath(Ib);
        int IdA = Data.Runs[Ia].Id;
        int IdB = Data.Runs[Ib].Id;
        FString TA = TimeText(Data.Runs[Ia].Time);
        FString TB = TimeText(Data.Runs[Ib].Time);
        TArray<float64> Sa = RunSplits(Ia, A);
        TArray<float64> Sb = RunSplits(Ib, A);
        bool bOk = Sa.Num() == Sections && Sb.Num() == Sections;
        if (View == 1)
        {
            Menu.SetLine(Menu.Left[0], f"COMPARE   A  #{IdA} {TA}     B  #{IdB} {TB}", Accent);
            float64 Total = Data.Runs[Ia].Time - Data.Runs[Ib].Time;
            FString TotalStr = SignedTime(Total);
            Menu.SetLine(Menu.Left[1], f"A is {TotalStr} against B", Total <= 0 ? VhrGreen() : VhrRed());
            Menu.SetLine(Menu.Left[2], "SECTION   A          B          A - B       A speed  B speed", VhrGrey());
            float64 BestD = 1e9;
            float64 WorstD = -1e9;
            int BestK = -1;
            int WorstK = -1;
            for (int k = 0; k < Sections && k < VHR_ROWS - 6 && bOk; k++)
            {
                float64 FromA = k == 0 ? 0 : Sa[k - 1];
                float64 FromB = k == 0 ? 0 : Sb[k - 1];
                int No = k + 1;
                FString Nm = k == Sections - 1 ? "Finish" : f"S{No}";
                FString Cur = k == SelSection ? ">" : " ";
                FString NameStr = Pad(Nm, 9);
                if (Sa[k] < 0 || Sb[k] < 0 || FromA < 0 || FromB < 0)
                {
                    Menu.SetLine(Menu.Left[3 + k], f"{Cur}{NameStr} --", VhrGrey());
                    continue;
                }
                float64 DA = Sa[k] - FromA;
                float64 DB = Sb[k] - FromB;
                float64 D = DA - DB;
                if (D < BestD)
                {
                    BestD = D;
                    BestK = k;
                }
                if (D > WorstD)
                {
                    WorstD = D;
                    WorstK = k;
                }
                FString SA = Pad(SecondsText(DA), 10);
                FString SB = Pad(SecondsText(DB), 10);
                FString SD = Pad(SignedTime(D), 11);
                FVector StA = SectionStats(Ia, FromA, Sa[k]);
                FVector StB = SectionStats(Ib, FromB, Sb[k]);
                int VA = Math::RoundToInt(StA.Z);
                int VB = Math::RoundToInt(StB.Z);
                FLinearColor C = D <= 0 ? VhrGreen() : VhrRed();
                if (k == SelSection)
                    C = Accent;
                Menu.SetLine(Menu.Left[3 + k], f"{Cur}{NameStr} {SA} {SB} {SD} {VA}     {VB}", C);
            }
            if (!bOk)
                Menu.SetLine(Menu.Left[3], "These two runs have no matching section data on this route.", VhrGrey());
            if (BestK >= 0)
            {
                int BestNo = BestK + 1;
                int WorstNo = WorstK + 1;
                FString BestStr = SignedTime(BestD);
                FString WorstStr = SignedTime(WorstD);
                Menu.SetLine(Menu.Left[15], f"A gained most in S{BestNo} ({BestStr})", VhrGreen());
                Menu.SetLine(Menu.Left[16], f"A lost most in S{WorstNo} ({WorstStr})", VhrRed());
            }
            // Right: the scanned section.
            int SecNo = SelSection + 1;
            Menu.SetLine(Menu.Right[0], f"SECTION {SecNo}", Accent);
            if (bOk)
            {
                float64 A0 = SectionStart(Ia, SelSection);
                float64 A1 = SectionEnd(Ia, SelSection);
                float64 B0 = SectionStart(Ib, SelSection);
                float64 B1 = SectionEnd(Ib, SelSection);
                if (A0 >= 0 && B0 >= 0)
                {
                    FVector Xa = SectionStats(Ia, A0, A1);
                    FVector Xb = SectionStats(Ib, B0, B1);
                    int La = Math::RoundToInt(Xa.X / 100.0);
                    int Lb = Math::RoundToInt(Xb.X / 100.0);
                    int Ta = Math::RoundToInt(Xa.Y);
                    int Tb = Math::RoundToInt(Xb.Y);
                    Menu.SetLine(Menu.Right[1], f"Path   A {La} m   B {Lb} m", VhrWhite());
                    Menu.SetLine(Menu.Right[2], f"Top speed   A {Ta}   B {Tb}", VhrWhite());
                }
            }
            DrawAllPlot(Ia, Ib, 640, 400, Accent);
            Menu.SetLine(Menu.Footer, "Click a section to look closer.   Replay this runs both through it.   Backspace goes back to the list.", VhrGrey());
            return;
        }
        // View 2: replay
        int SecNo2 = SelSection + 1;
        Menu.SetLine(Menu.Left[0], f"REPLAY   section {SecNo2}   A #{IdA}  vs  B #{IdB}", Accent);
        DrawAllPlot(Ia, Ib, 920, 640, Accent);
        float64 TAs = SectionStart(Ia, SelSection) + ReplayT;
        float64 TBs = SectionStart(Ib, SelSection) + ReplayT;
        float64 SpA = (PosAt(Ia, TAs + 0.1) - PosAt(Ia, TAs - 0.1)).Size() / 0.2;
        float64 SpB = (PosAt(Ib, TBs + 0.1) - PosAt(Ib, TBs - 0.1)).Size() / 0.2;
        int IA = Math::RoundToInt(SpA);
        int IB = Math::RoundToInt(SpB);
        int Gap = Math::RoundToInt((PosAt(Ia, TAs) - PosAt(Ib, TBs)).Size() / 100.0);
        FString Clock = SecondsText(ReplayT);
        FString Paused = bReplayPaused ? "  paused" : "";
        Menu.SetLine(Menu.Right[0], f"{Clock}   x{ReplaySpeed}{Paused}", Accent);
        Menu.SetLine(Menu.Right[1], f"A  speed {IA}", Accent);
        Menu.SetLine(Menu.Right[2], f"B  speed {IB}", VhrWhite());
        Menu.SetLine(Menu.Right[3], f"Gap between them  {Gap} m", VhrGrey());
        Menu.SetLine(Menu.Right[5], "SECTIONS  (click one to replay it)", Accent);
        for (int k = 0; k < Sections && k < VHR_ROWS - 8 && bOk; k++)
        {
            float64 FromA = k == 0 ? 0 : Sa[k - 1];
            float64 FromB = k == 0 ? 0 : Sb[k - 1];
            int No = k + 1;
            FString Nm = k == Sections - 1 ? "Finish" : f"S{No}";
            FString Cur = k == SelSection ? ">" : " ";
            FString NameStr = Pad(Nm, 8);
            if (Sa[k] < 0 || Sb[k] < 0 || FromA < 0 || FromB < 0)
            {
                Menu.SetLine(Menu.Right[6 + k], f"{Cur}{NameStr} --", VhrGrey());
                continue;
            }
            float64 D = (Sa[k] - FromA) - (Sb[k] - FromB);
            FString SD = SignedTime(D);
            Menu.SetLine(Menu.Right[6 + k], f"{Cur}{NameStr} {SD}", k == SelSection ? Accent : (D <= 0 ? VhrGreen() : VhrRed()));
        }
        Menu.SetLine(Menu.Footer, "Left / Right  other section      P  play / pause      Backspace  back to the list", VhrGrey());
    }

    // ---- MAP ----
    void PageMap(FLinearColor Accent)
    {
        int A = Data.Active;
        int Ref = RefRunIndex(A);
        int Sel = SelectedRunIndex();
        Menu.BeginMap();
        if (Ref < 0)
        {
            Menu.SetLine(Menu.Left[0], "Nothing mapped yet - complete a run on this map.", VhrGrey());
            Menu.EndMap();
            Menu.SetLine(Menu.Footer, "Finish a run and it is mapped automatically.", VhrGrey());
            return;
        }
        Cursor = Math::Min(Cursor, Data.Runs[Ref].Points.Num() - 1);
        // Bounds of everything drawn (top-down: screen x = world Y, screen y = -world X).
        float64 MinX = 1e12;
        float64 MaxX = -1e12;
        float64 MinY = 1e12;
        float64 MaxY = -1e12;
        for (int i = 0; i < Data.Runs[Ref].Points.Num(); i++)
        {
            FVector P = Data.Runs[Ref].Points[i];
            MinX = Math::Min(MinX, P.Y);
            MaxX = Math::Max(MaxX, P.Y);
            MinY = Math::Min(MinY, -P.X);
            MaxY = Math::Max(MaxY, -P.X);
        }
        float64 Span = Math::Max(Math::Max(MaxX - MinX, MaxY - MinY), 100.0);
        float64 Scale = 570.0 / Span;
        float64 OffX = 460.0 - (MinX + MaxX) * 0.5 * Scale;
        float64 OffY = 320.0 - (MinY + MaxY) * 0.5 * Scale;
        MenuMapOffX = OffX;
        MenuMapOffY = OffY;
        MenuMapScale = Scale;

        // The reference path: a plain grey line, with every other section a shade lighter so the sections can be told apart.
        int StepR = Math::Max(1, Math::FloorToInt(Data.Runs[Ref].Points.Num() / 600.0));
        TArray<float64> RefSplits = RunSplits(Ref, Data.Active);
        for (int i = 0; i < Data.Runs[Ref].Points.Num(); i += StepR)
        {
            FVector P = Data.Runs[Ref].Points[i];
            int SecI = 0;
            if (i < Data.Runs[Ref].Times.Num())
            {
                for (int k = 0; k < RefSplits.Num(); k++)
                {
                    if (RefSplits[k] >= 0 && Data.Runs[Ref].Times[i] > RefSplits[k])
                        SecI = k + 1;
                }
            }
            float64 Sh = (SecI % 2) == 0 ? 0.55 : 0.8;
            Menu.Dot(OffX + P.Y * Scale, OffY - P.X * Scale, 5, FLinearColor(Sh, Sh, Sh + 0.03, 0.7), true);
        }
        // Selected run (from the RUNS tab), drawn over it: green where that section was faster than the reference, red where slower.
        EnsureGhostPath(Sel);
        if (Sel >= 0 && Data.Runs[Sel].Points.Num() > 1)
        {
            int Step = Math::Max(1, Math::FloorToInt(Data.Runs[Sel].Points.Num() / 500.0));
            TArray<float64> PSplits = RunSplits(Sel, Data.Active);
            TArray<float64> PDiffs = SectionDiffs(Sel);
            for (int i = 0; i < Data.Runs[Sel].Points.Num(); i += Step)
            {
                FVector P = Data.Runs[Sel].Points[i];
                FLinearColor Dc = PathDotColour(Sel, i, PSplits, PDiffs, FLinearColor(0.3, 0.9, 1.0, 1));
                Menu.Dot(OffX + P.Y * Scale, OffY - P.X * Scale, 7, FLinearColor(Dc.R, Dc.G, Dc.B, 1.0), true);
            }
        }
        FVector S0 = Data.Runs[Ref].Points[0];
        FVector SN = Data.Runs[Ref].Points[Data.Runs[Ref].Points.Num() - 1];
        Menu.Dot(OffX + S0.Y * Scale, OffY - S0.X * Scale, 14, VhrGreen(), true);
        Menu.Label(OffX + S0.Y * Scale + 10, OffY - S0.X * Scale - 10, "START", 12, VhrGreen());
        Menu.Dot(OffX + SN.Y * Scale, OffY - SN.X * Scale, 14, VhrRed(), true);
        Menu.Label(OffX + SN.Y * Scale + 10, OffY - SN.X * Scale - 10, "FINISH", 12, VhrRed());

        int Gates = Data.Routes[A].Gates.Num();
        SelGate = Math::Max(0, Math::Min(SelGate, Gates - 1));
        for (int g = 0; g < Gates; g++)
        {
            FVector P = Data.Routes[A].Gates[g];
            float64 X = OffX + P.Y * Scale;
            float64 Y = OffY - P.X * Scale;
            FLinearColor C = g == SelGate ? Accent : FLinearColor(0.3, 0.85, 1.0, 1);
            float64 Ringd = Math::Max(Data.Routes[A].GateRadius * 2.0 * Scale, 24.0);
            Menu.Ring(X, Y, Ringd, FLinearColor(C.R, C.G, C.B, 0.3));
            Menu.Dot(X, Y, g == SelGate ? 18 : 12, C, true);
            int No = g + 1;
            Menu.Label(X + 12, Y - 12, f"{No}", 14, C);
        }
        FVector CP = Data.Runs[Ref].Points[Cursor];
        Menu.Dot(OffX + CP.Y * Scale, OffY - CP.X * Scale, 10, VhrWhite(), true);
        int ReplayOtherIdx = Sel >= 0 ? ReplayOther(Sel) : -1;
        bool bShowReplay = bReplay && Sel >= 0 && ReplayOtherIdx >= 0;
        FVector RA = FVector(0, 0, 0);
        FVector RB = FVector(0, 0, 0);
        float64 SpeedA = 0;
        float64 SpeedB = 0;
        if (bShowReplay)
        {
            float64 TA = SectionStart(Sel, SelSection) + ReplayT;
            float64 TB = SectionStart(ReplayOtherIdx, SelSection) + ReplayT;
            RA = PosAt(Sel, TA);
            RB = PosAt(ReplayOtherIdx, TB);
            SpeedA = (PosAt(Sel, TA + 0.1) - PosAt(Sel, TA - 0.1)).Size() / 0.2;
            SpeedB = (PosAt(ReplayOtherIdx, TB + 0.1) - PosAt(ReplayOtherIdx, TB - 0.1)).Size() / 0.2;
            Menu.Dot(OffX + RB.Y * Scale, OffY - RB.X * Scale, 22, VhrWhite(), true);
            Menu.Label(OffX + RB.Y * Scale + 12, OffY - RB.X * Scale - 12, "B", 14, VhrWhite());
            Menu.Dot(OffX + RA.Y * Scale, OffY - RA.X * Scale, 22, Accent, true);
            Menu.Label(OffX + RA.Y * Scale + 12, OffY - RA.X * Scale + 4, "A", 14, Accent);
        }
        Menu.EndMap();

        // Right: checkpoint list.
        int RefId = Data.Runs[Ref].Id;
        int Pct = Math::FloorToInt(100.0 * Cursor / Math::Max(1, Data.Runs[Ref].Points.Num() - 1));
        FString Mode = Data.Routes[A].bAuto ? "auto, 10 equal sections" : "your checkpoints";
        FString ActName = Data.Routes[A].Name;
        Menu.SetLine(Menu.Right[0], f"CHECKPOINTS  {ActName}  ({Mode})", Accent);
        Menu.SetLine(Menu.Right[1], f"Path: run #{RefId}   cursor {Pct} of 100", VhrGrey());
        Menu.SetLine(Menu.Right[2], "NO   ALONG   BEST SECTION", VhrGrey());
        int Lines = Math::Min(Gates, VHR_ROWS - 4);
        for (int g = 0; g < Lines; g++)
        {
            int No = g + 1;
            int Along = Math::FloorToInt(100.0 * Progress(Ref, Data.Routes[A].Gates[g]) / Math::Max(1, Data.Runs[Ref].Points.Num() - 1));
            FString Best = "--";
            if (Data.Routes[A].GoldRunIds.Num() == Gates + 1 && Data.Routes[A].GoldRunIds[g] >= 0)
                Best = SecondsText(Data.Routes[A].Golds[g]);
            FString Mark = g == SelGate ? ">" : " ";
            FString NoStr = Pad(f"{No}", 4);
            FString AlongStr = Pad(f"{Along}", 7);
            Menu.SetLine(Menu.Right[3 + g], f"{Mark}{NoStr} {AlongStr} {Best}", g == SelGate ? Accent : VhrWhite());
        }
        if (bShowReplay)
        {
            int SecNo = SelSection + 1;
            int IdA = Data.Runs[Sel].Id;
            int IdB = Data.Runs[ReplayOtherIdx].Id;
            int SpA = Math::RoundToInt(SpeedA);
            int SpB = Math::RoundToInt(SpeedB);
            FString Clock = SecondsText(ReplayT);
            float64 DurA = SectionEnd(Sel, SelSection) - SectionStart(Sel, SelSection);
            float64 DurB = SectionEnd(ReplayOtherIdx, SelSection) - SectionStart(ReplayOtherIdx, SelSection);
            FString DA = SecondsText(DurA);
            FString DB = SecondsText(DurB);
            for (int c = 1; c < VHR_ROWS; c++)
                Menu.SetLine(Menu.Right[c], "", VhrGrey());
            Menu.SetLine(Menu.Right[0], f"REPLAY  section {SecNo}   {Clock}", Accent);
            Menu.SetLine(Menu.Right[1], "Both runs start the section together.", VhrGrey());
            Menu.SetLine(Menu.Right[3], f"A  run #{IdA}   {DA}   speed {SpA}", Accent);
            Menu.SetLine(Menu.Right[4], f"B  run #{IdB}   {DB}   speed {SpB}", VhrWhite());
            float64 Lead = DurB - DurA;
            FString LeadStr = SignedTime(DurA - DurB);
            Menu.SetLine(Menu.Right[6], f"Section time A vs B  {LeadStr}", Lead >= 0 ? VhrGreen() : VhrRed());
            int Gap = Math::RoundToInt((RA - RB).Size() / 100.0);
            Menu.SetLine(Menu.Right[7], f"Distance between them  {Gap} m", VhrGrey());
            Menu.SetLine(Menu.Footer, "P  stop / restart      Left / Right on the RUNS page picks the section", VhrGrey());
            return;
        }
        // Routes (this used to be its own tab).
        MapRouteRow = -1;
        int RRow = 4 + Lines;
        if (RRow + 1 + Data.Routes.Num() <= VHR_ROWS - 1)
        {
            Menu.SetLine(Menu.Right[RRow], "ROUTES   (click one to make it active)", Accent);
            MapRouteRow = RRow + 1;
            for (int r = 0; r < Data.Routes.Num() && RRow + 1 + r < VHR_ROWS - 1; r++)
            {
                FString Nm = Pad(Data.Routes[r].Name, 9);
                FString Pb = Data.Routes[r].PbRunId >= 0 ? TimeText(Data.Routes[r].PbTime) : "--";
                int Gn = Data.Routes[r].Gates.Num();
                int RadCm = Math::FloorToInt(Data.Routes[r].GateRadius);
                float64 RadM = RadCm / 100.0;
                FString RadStr = SecondsText(RadM).Replace("s", "");
                FString Cp = Pad(f"{Gn} cp", 7);
                FString PbPad = Pad(Pb, 11);
                FString Act = r == A ? ">" : " ";
                Menu.SetLine(Menu.Right[RRow + 1 + r], f"{Act} {Nm} {Cp} PB {PbPad} size {RadStr} m", r == A ? Accent : VhrWhite());
            }
        }
        Menu.SetLine(Menu.Footer, "Left / Right  cursor (Shift = 10)    Enter  add checkpoint    Up / Down  select checkpoint    Delete  remove    Insert  move to cursor", VhrGrey());
        Menu.SetLine(Menu.Footer2, "R  next route    N  new route    A  re-cut as 10    [ ]  checkpoint size    Home  cursor to checkpoint    F6 / Backspace  close", VhrGrey());
    }

    // ---- ROUTES ----
    void PageRoutes(FLinearColor Accent)
    {
        SelRoute = Math::Max(0, Math::Min(SelRoute, Data.Routes.Num() - 1));
        for (int r = 0; r < Data.Routes.Num() && r < VHR_ROWS; r++)
        {
            FString Mark = r == SelRoute ? ">" : " ";
            FString Nm = Data.Routes[r].Name;
            int Gates = Data.Routes[r].Gates.Num();
            FString Mode = Data.Routes[r].bAuto ? "auto" : "custom";
            FString Pb = Data.Routes[r].PbRunId >= 0 ? TimeText(Data.Routes[r].PbTime) : "--";
            FString Active = r == Data.Active ? "  ACTIVE" : "";
            int RadiusCm = Math::FloorToInt(Data.Routes[r].GateRadius);
            float64 RadiusM = RadiusCm / 100.0;
            FLinearColor C = r == SelRoute ? Accent : (r == Data.Active ? VhrWhite() : VhrGrey());
            FString NameStr = Pad(Nm, 10);
            FString GateStr = Pad(f"{Gates} checkpoints", 16);
            FString ModeStr = Pad(Mode, 7);
            FString PbStr = Pad(Pb, 10);
            FString RadStr = SecondsText(RadiusM).Replace("s", "");
            Menu.SetLine(Menu.Left[r], f"{Mark} {NameStr} {GateStr} {ModeStr} PB {PbStr} gate {RadStr} m{Active}", C);
        }
        Menu.SetLine(Menu.Right[0], "ROUTES", Accent);
        Menu.SetLine(Menu.Right[1], "Each route is its own set of", VhrGrey());
        Menu.SetLine(Menu.Right[2], "numbered checkpoints with its own", VhrGrey());
        Menu.SetLine(Menu.Right[3], "PB and best sections. All your runs", VhrGrey());
        Menu.SetLine(Menu.Right[4], "are timed against whichever route", VhrGrey());
        Menu.SetLine(Menu.Right[5], "is active.", VhrGrey());
        Menu.SetLine(Menu.Right[7], "Auto routes cut the reference run", VhrGrey());
        Menu.SetLine(Menu.Right[8], "into 10 equal sections. Placing a", VhrGrey());
        Menu.SetLine(Menu.Right[9], "checkpoint makes a route custom.", VhrGrey());
        Menu.SetLine(Menu.Footer, "Up / Down  select      Enter  make active      Insert  new route      Delete  remove route", VhrGrey());
        Menu.SetLine(Menu.Footer2, "Home  re-cut as 10 equal sections      Left / Right  checkpoint size      F6 / Backspace  close", VhrGrey());
    }

    // ---- STATS ----
    float64 MedianOf(const TArray<float64>& In)
    {
        TArray<float64> V = In;
        int N = V.Num();
        if (N == 0)
            return 0;
        for (int a = 1; a < N; a++)
        {
            float64 Key = V[a];
            int b = a - 1;
            while (b >= 0 && V[b] > Key)
            {
                V[b + 1] = V[b];
                b--;
            }
            V[b + 1] = Key;
        }
        if ((N % 2) == 1)
            return V[N >> 1];
        return (V[(N >> 1) - 1] + V[N >> 1]) * 0.5;
    }

    void PageStats(FLinearColor Accent)
    {
        int A = Data.Active;
        int Sections = Data.Routes[A].Gates.Num() + 1;
        FString RouteName = Data.Routes[A].Name;
        // Every finished run on this route, newest first.
        TArray<float64> Times;
        TArray<FString> Days;
        float64 Sum10 = 0;
        int N10 = 0;
        for (int i = Data.Runs.Num() - 1; i >= 0; i--)
        {
            if (Data.Runs[i].Outcome != "Completed" || !IsOnRoute(Data.Runs[i], A))
                continue;
            Times.Add(Data.Runs[i].Time);
            Days.Add(Data.Runs[i].Utc.LeftChop(9));
            if (N10 < 10)
            {
                Sum10 += Data.Runs[i].Time;
                N10++;
            }
        }
        int Done = Times.Num();
        int Stored = Data.Runs.Num() - CountGhosts();
        int Lifetime = Math::Max(Data.TotalAttempts, Stored);
        bool bPb = Data.Routes[A].PbRunId >= 0;
        float64 PbT = Data.Routes[A].PbTime;
        float64 RefT = RefTimeFor(A);
        bool bRef = RefT > 0;
        FString RefNm = RefName();

        // ---- left: the numbers ----
        Menu.SetLine(Menu.Left[0], f"{MapName}  -  {RouteName}", Accent);
        int Resets = Data.TotalResets;
        Menu.SetLine(Menu.Left[2], f"Attempts (all time)   {Lifetime}      resets {Resets}", VhrWhite());
        int OneIn = Done > 0 ? Math::RoundToInt(Lifetime * 1.0 / Done) : 0;
        Menu.SetLine(Menu.Left[3], f"Finished              {Done}      (about 1 in {OneIn} attempts)", VhrWhite());
        if (bPb)
        {
            FString Pb = TimeText(PbT);
            int PbId = Data.Routes[A].PbRunId;
            Menu.SetLine(Menu.Left[4], f"Route PB              {Pb}      (run #{PbId})", VhrGold());
        }
        float64 Sob = BestToFinish(A, 0, false);
        float64 SobRuns = BestToFinish(A, 0, true);
        if (Sob > 0)
        {
            FString SobStr = TimeText(Sob);
            FString Gap = bRef ? SignedTime(Sob - RefT) : "";
            Menu.SetLine(Menu.Left[5], f"SoB (any attempt)     {SobStr}      {Gap}", VhrWhite());
        }
        else
            Menu.SetLine(Menu.Left[5], "SoB (any attempt)     -- (needs every section measured)", VhrGrey());
        if (SobRuns > 0)
        {
            FString RunsStr = TimeText(SobRuns);
            FString Gap = bRef ? SignedTime(SobRuns - RefT) : "";
            Menu.SetLine(Menu.Left[6], f"SoB (finished runs)  {RunsStr}      {Gap}", VhrWhite());
        }
        else
            Menu.SetLine(Menu.Left[6], "SoB (finished runs)  --", VhrGrey());
        float64 Med = MedianOf(Times);
        if (Done > 0)
        {
            FString MedStr = TimeText(Med);
            FString MedGap = bRef ? SignedTime(Med - RefT) : "";
            Menu.SetLine(Menu.Left[7], f"Median finish        {MedStr}      {MedGap} vs {RefNm}", VhrWhite());
        }
        if (N10 > 0)
        {
            FString Avg = TimeText(Sum10 / N10);
            Menu.SetLine(Menu.Left[8], f"Average of last {N10}    {Avg}", VhrWhite());
        }

        // ---- left: where the free time is (PB section vs best section ever); Left / Right scrolls when there are more than 10 sections ----
        TArray<float64> Gaps;
        float64 MaxGap = 0.001;
        float64 TotalGap = 0;
        int ShowSec = Math::Min(Sections, 10);
        SecScroll = Math::Max(0, Math::Min(SecScroll, Math::Max(0, Sections - ShowSec)));
        bool bHaveSplits = Data.Routes[A].PbSplits.Num() == Sections && Data.Routes[A].Golds.Num() == Sections && Data.Routes[A].GoldRunIds.Num() == Sections;
        for (int k = 0; k < Sections; k++)
        {
            float64 G = 0;
            if (bHaveSplits && Data.Routes[A].GoldRunIds[k] != -1)
            {
                float64 PbFrom = k == 0 ? 0 : Data.Routes[A].PbSplits[k - 1];
                if (PbFrom >= 0 && Data.Routes[A].PbSplits[k] >= 0)
                    G = Math::Max(0.0, (Data.Routes[A].PbSplits[k] - PbFrom) - Data.Routes[A].Golds[k]);
            }
            Gaps.Add(G);
            TotalGap += G;
            if (k >= SecScroll && k < SecScroll + ShowSec)
                MaxGap = Math::Max(MaxGap, G);
        }
        FString TotalStr = SecondsText(TotalGap);
        FString SecMore = Sections > ShowSec ? "   (Left / Right = more)" : "";
        Menu.SetLine(Menu.Left[10], f"WHERE THE FREE TIME IS   ({TotalStr} to find){SecMore}", Accent);
        Menu.SetLine(Menu.Left[11], "SECTION   PB        BEST      TO FIND", VhrGrey());
        for (int j = 0; j < ShowSec && 12 + j < VHR_ROWS; j++)
        {
            int k = SecScroll + j;
            FString Nm = SecName(k, Sections);
            FString PbS = "--";
            FString BestS = "--";
            if (bHaveSplits)
            {
                float64 PbFrom = k == 0 ? 0 : Data.Routes[A].PbSplits[k - 1];
                if (PbFrom >= 0 && Data.Routes[A].PbSplits[k] >= 0)
                    PbS = SecondsText(Data.Routes[A].PbSplits[k] - PbFrom);
                if (Data.Routes[A].GoldRunIds[k] != -1)
                    BestS = SecondsText(Data.Routes[A].Golds[k]);
            }
            FString GapS = Gaps[k] > 0.0005 ? SignedTime(Gaps[k]) : "";
            FString NameStr = Pad(Nm, 9);
            FString PbPad = Pad(PbS, 9);
            FString BestPad = Pad(BestS, 9);
            bool bBig = Gaps[k] >= MaxGap - 0.0005 && Gaps[k] > 0.0005;
            Menu.SetLine(Menu.Left[12 + j], f"{NameStr} {PbPad} {BestPad} {GapS}", bBig ? VhrGold() : VhrWhite());
            if (Gaps[k] > 0.0005)
            {
                float64 Bw = 6.0 + Gaps[k] / MaxGap * 330.0;
                FLinearColor Bc = bBig ? VhrGold() : FLinearColor(0.45, 0.7, 1.0, 1);
                Menu.UseBar(535, VHR_ROW_Y + (12 + j) * VHR_ROW_H + 6, Bw, 13, FLinearColor(Bc.R, Bc.G, Bc.B, 0.85));
            }
        }

        // ---- right: progress by day (7 rows; the wheel / Up / Down scrolls to older days) ----
        FLinearColor Brk = FLinearColor(1, 1, 1, 0.22);
        TArray<FString> UDays;
        TArray<int> UCount;
        TArray<float64> UBest;
        for (int i = 0; i < Times.Num(); i++)
        {
            int Ix = -1;
            for (int u = 0; u < UDays.Num(); u++)
            {
                if (UDays[u] == Days[i])
                    Ix = u;
            }
            if (Ix < 0)
            {
                if (UDays.Num() >= 400)
                    continue;
                UDays.Add(Days[i]);
                UCount.Add(0);
                UBest.Add(Times[i]);
                Ix = UDays.Num() - 1;
            }
            UCount[Ix] = UCount[Ix] + 1;
            UBest[Ix] = Math::Min(UBest[Ix], Times[i]);
        }
        int DayRows = 7;
        StatScroll = Math::Max(0, Math::Min(StatScroll, Math::Max(0, UDays.Num() - DayRows)));
        FString NowDay = FDateTime::UtcNow().ToString().LeftChop(9);
        int DaysTotal = UDays.Num();
        FString DayMore = DaysTotal > DayRows ? f"  {DaysTotal} days, wheel" : "";
        Menu.SetLine(Menu.Right[0], f"PROGRESS BY DAY (bar = best){DayMore}", Accent);
        Menu.SetLine(Menu.Right[1], "DAY        FINISHES   BEST       MEDIAN", VhrGrey());
        float64 Fast = 1e9;
        float64 Slow = 0;
        for (int u = 0; u < UDays.Num(); u++)
        {
            Fast = Math::Min(Fast, UBest[u]);
            Slow = Math::Max(Slow, UBest[u]);
        }
        for (int r = 0; r < DayRows; r++)
        {
            int u = StatScroll + r;
            if (u >= UDays.Num())
                break;
            TArray<float64> DayTimes;
            for (int i = 0; i < Times.Num(); i++)
            {
                if (Days[i] == UDays[u])
                    DayTimes.Add(Times[i]);
            }
            float64 DayMed = MedianOf(DayTimes);
            FString DayTxt = UDays[u] == NowDay ? "today" : UkDay(UDays[u]);
            FString DayPad = Pad(DayTxt, 10);
            int Cn = UCount[u];
            FString CnPad = Pad(f"{Cn}", 10);
            FString BestStr = TimeText(UBest[u]);
            FString BestPad = Pad(BestStr, 10);
            FString MedStr = TimeText(DayMed);
            bool bFastest = UBest[u] <= Fast + 0.0005;
            bool bToday = UDays[u] == NowDay;
            Menu.SetLine(Menu.Right[2 + r], f"{DayPad} {CnPad} {BestPad} {MedStr}", bFastest ? VhrGold() : (bToday ? Accent : VhrWhite()));
            float64 Bw = 10.0 + (Slow - UBest[u]) / Math::Max(Slow - Fast, 0.05) * 90.0;
            FLinearColor Bc = bFastest ? VhrGold() : (bToday ? Accent : FLinearColor(0.45, 0.7, 1.0, 1));
            Menu.UseBar(VHR_RIGHT_X + 560, VHR_ROW_Y + (2 + r) * VHR_ROW_H + 6, Bw, 13, FLinearColor(Bc.R, Bc.G, Bc.B, 0.85));
        }
        Menu.UseBar(VHR_RIGHT_X, 388, 660, 1, Brk);

        // ---- right: how the finish times are spread ----
        if (Done > 1)
        {
            float64 Lo = 1e9;
            float64 Hi = 0;
            for (int i = 0; i < Times.Num(); i++)
            {
                Lo = Math::Min(Lo, Times[i]);
                Hi = Math::Max(Hi, Times[i]);
            }
            float64 Width = 0.25;
            int Buckets = 8;
            TArray<int> Counts;
            for (int b = 0; b < Buckets; b++)
                Counts.Add(0);
            int MaxC = 1;
            for (int i = 0; i < Times.Num(); i++)
            {
                int B = Math::Min(Buckets - 1, Math::FloorToInt((Times[i] - Lo) / Width));
                Counts[B] = Counts[B] + 1;
                MaxC = Math::Max(MaxC, Counts[B]);
            }
            Menu.SetLine(Menu.Right[10], "HOW YOUR FINISHES ARE SPREAD   (runs per band)", Accent);
            for (int b = 0; b < Buckets; b++)
            {
                float64 From = Lo + b * Width;
                float64 To = From + Width;
                FString FromS = SecondsText(From);
                FString ToS = SecondsText(To);
                int C = Counts[b];
                bool bPbBand = bPb && PbT >= From && PbT < To + 0.0001;
                bool bMedBand = Med >= From && Med < To + 0.0001;
                FString Tag = bPbBand ? "  PB" : (bMedBand ? "  median" : "");
                FString Rng = b == Buckets - 1 ? Pad(f"{FromS} and slower", 22) : Pad(f"{FromS} - {ToS}", 22);
                Menu.SetLine(Menu.Right[11 + b], f"{Rng} {C}{Tag}", bPbBand ? VhrGold() : (bMedBand ? Accent : VhrWhite()));
                float64 Bw = 4.0 + Counts[b] / (MaxC * 1.0) * 190.0;
                FLinearColor Bc = bPbBand ? VhrGold() : (bMedBand ? Accent : FLinearColor(0.45, 0.7, 1.0, 1));
                if (C > 0)
                    Menu.UseBar(VHR_RIGHT_X + 440, VHR_ROW_Y + (11 + b) * VHR_ROW_H + 6, Bw, 13, FLinearColor(Bc.R, Bc.G, Bc.B, 0.85));
            }
            Menu.UseBar(VHR_RIGHT_X, 651, 660, 1, Brk);

            // ---- right: every finish as a dot, oldest on the left, faster = higher up ----
            float64 CW = 660.0;
            float64 CH = 130.0;
            float64 CY = 684.0;
            Menu.KeyItem(VHR_RIGHT_X, 656, "ALL FINISHES", Accent, false);
            Menu.KeyItem(VHR_RIGHT_X + 190, 656, "each run", FLinearColor(0.45, 0.7, 1.0, 1), true);
            Menu.KeyItem(VHR_RIGHT_X + 330, 656, "PB", VhrGold(), true);
            Menu.KeyItem(VHR_RIGHT_X + 400, 656, "median", Accent, true);
            Menu.BeginMap();
            float64 Top = Math::Min(Hi, Med + 1.0);
            Top = Math::Max(Top, Lo + 0.3);
            float64 Span = Top - Lo;
            int N = Times.Num();
            int Stride = Math::Max(1, Math::CeilToInt(N / 330.0));
            for (int k = N - 1; k >= 0; k -= Stride)
            {
                float64 Tm = Times[k];
                float64 Xp = 8.0 + (N - 1 - k) * 1.0 / Math::Max(1, N - 1) * (CW - 16.0);
                float64 Yp = 8.0 + Math::Min(1.0, (Tm - Lo) / Span) * (CH - 16.0);
                bool bPbRun = bPb && Tm <= PbT + 0.0005;
                FLinearColor Dc = bPbRun ? VhrGold() : (Tm > Top ? FLinearColor(0.6, 0.6, 0.65, 0.8) : FLinearColor(0.45, 0.7, 1.0, 0.9));
                Menu.Dot(Xp, Yp, bPbRun ? 9 : 4, Dc, true);
            }
            Menu.EndMap();
            float64 MedY = CY + 8.0 + Math::Min(1.0, (Med - Lo) / Span) * (CH - 16.0);
            Menu.UseBar(VHR_RIGHT_X, MedY, CW, 1, FLinearColor(Accent.R, Accent.G, Accent.B, 0.7));
            if (bPb)
            {
                float64 PbY = CY + 8.0 + Math::Min(1.0, Math::Max(0.0, (PbT - Lo) / Span)) * (CH - 16.0);
                Menu.UseBar(VHR_RIGHT_X, PbY, CW, 1, FLinearColor(1.0, 0.85, 0.2, 0.7));
            }
        }
        Menu.SetLine(Menu.Footer, "TO FIND = how much faster your best section ever is than the one in your PB run.   Chart: oldest finish on the left, faster = higher.", VhrGrey());
        Menu.SetLine(Menu.Footer2, "Wheel / Up / Down  older days      Left / Right  more sections      Number keys or Tab  pages      F6  close", VhrGrey());
    }

    // ---- SETTINGS ----
    // The list is built from ids so that the HUD items can pop out under "Split HUD" while it is on:
    // 0 markers, 1 numbers, 2 split HUD, 20-27 HUD items, 3 colour, 4 minimap, 6 fit route, 5 radius, 7 delete runs.
    TArray<int> SettingIds()
    {
        TArray<int> Ids;
        Ids.Add(0);
        Ids.Add(1);
        Ids.Add(2);
        if (Settings.bHud)
        {
            Ids.Add(27);
            Ids.Add(20);
            Ids.Add(21);
            Ids.Add(22);
            Ids.Add(23);
            Ids.Add(24);
            Ids.Add(25);
            Ids.Add(26);
            Ids.Add(28);
            Ids.Add(29);
        }
        Ids.Add(9);
        Ids.Add(10);
        Ids.Add(3);
        Ids.Add(4);
        if (Settings.bMiniMap)
            Ids.Add(6);
        Ids.Add(5);
        Ids.Add(12);
        Ids.Add(13);
        Ids.Add(14);
        Ids.Add(8);
        Ids.Add(30);
        Ids.Add(31);
        Ids.Add(32);
        Ids.Add(33);
        Ids.Add(34);
        Ids.Add(35);
        Ids.Add(7);
        return Ids;
    }

    FString LookName(int L)
    {
        if (L == 1) return "Chill";
        if (L == 2) return "Matrix";
        if (L == 3) return "Neon";
        if (L == 4) return "Chaos";
        return "Classic";
    }

    FLinearColor LookAccent()
    {
        int L = Settings.Look;
        if (L == 1) return FLinearColor(0.56, 0.78, 1.0, 1);
        if (L == 2) return FLinearColor(0.35, 1.0, 0.45, 1);
        if (L == 3) return FLinearColor(1.0, 0.25, 0.85, 1);
        if (L == 4) return FLinearColor(1.0, 0.9, 0.1, 1);
        return VhrTheme::Accent(Settings.Theme);
    }

    int TabCount()
    {
        return Settings.Layout == 1 ? VhrTab::Count : VhrTab::Count - 1;
    }

    bool IsRunsTab()
    {
        return Tab == VhrTab::Runs || Tab == VhrTab::All;
    }

    FString SettingLabel(int Id)
    {
        if (Id == 0) { FString V = OnOff(Settings.bMarkers); return f"Checkpoint markers      {V}"; }
        if (Id == 1) { FString V = OnOff(Settings.bNumbers); return f"Checkpoint numbers      {V}"; }
        if (Id == 2) { FString V = OnOff(Settings.bHud); return f"Split HUD               {V}"; }
        if (Id == 9) { FString V = LookName(Settings.Look); return f"Look                    {V}"; }
        if (Id == 10) { FString V = Settings.Layout == 1 ? "Everything" : "Basic tabs"; return f"Layout                  {V}"; }
        if (Id == 3) { FString V = VhrTheme::Name(Settings.Theme); return f"Colour                  {V}"; }
        if (Id == 4) { FString V = OnOff(Settings.bMiniMap); return f"Minimap                 {V}"; }
        if (Id == 5) { FString V = OnOff(Settings.bRadius); return f"Checkpoint radius       {V}"; }
        if (Id == 8) { FString V = OnOff(Settings.bKeepFailed); return f"Keep failed paths     {V}"; }
        if (Id == 13) { FString V = Settings.CompareMode == 0 ? "PB" : (Settings.CompareMode == 1 ? "SoB (any attempt)" : "SoB (finished runs)"); return f"Compare against         {V}"; }
        if (Id == 12) { FString V = Settings.TrackMode == 0 ? "Every run" : (Settings.TrackMode == 1 ? "Finished runs only" : "PB only"); return f"Run tracking           {V}"; }
        if (Id == 14) { int K = Settings.HistoryKeep; FString V = f"{K}"; return f"History lines kept      {V}"; }
        if (Id >= 30 && Id <= 35)
        {
            FString Nm = "";
            if (Id == 30) Nm = "Key: menu";
            if (Id == 31) Nm = "Key: time trial";
            if (Id == 32) Nm = "Key: corner view (+Shift)";
            if (Id == 33) Nm = "Key: ghost window (+Shift)";
            if (Id == 34) Nm = "Key: trial checkpoint 1";
            if (Id == 35) Nm = "Key: trial checkpoint 2";
            FString V = ListenKey == Id ? "press a key (Esc cancels)" : KeyName(KeySetting(Id));
            return f"{Nm}   {V}";
        }
        if (Id == 6) { FString V = OnOff(Settings.bMiniFit); return f"   Fit route to minimap {V}"; }
        if (Id == 20) { FString V = OnOff(Settings.bHudDelta); return f"   Split line (+/-)      {V}"; }
        if (Id == 21) { FString V = OnOff(Settings.bHudRoute); return f"   Route name, sections  {V}"; }
        if (Id == 22) { FString V = OnOff(Settings.bHudCp); return f"   Next checkpoint, m    {V}"; }
        if (Id == 23) { FString V = OnOff(Settings.bHudPb); return f"   PB                    {V}"; }
        if (Id == 24) { FString V = OnOff(Settings.bHudSob); return f"   SoB (any attempt)     {V}"; }
        if (Id == 25) { FString V = OnOff(Settings.bHudSobRuns); return f"   SoB (completed runs)  {V}"; }
        if (Id == 26) { FString V = OnOff(Settings.bHudBpt); return f"   BPT (best possible)   {V}"; }
        if (Id == 27) { FString V = OnOff(Settings.bHudNotice); return f"   Messages (PB, missed) {V}"; }
        if (Id == 29) { FString V = OnOff(Settings.bHudBoard); return f"   Leaderboard place     {V}"; }
        if (Id == 28) { FString V = Settings.AttemptMode == 0 ? "Off" : (Settings.AttemptMode == 1 ? "Total" : "Session"); return f"   Attempts, resets      {V}"; }
        return bConfirmWipe ? "Delete ALL runs on this map - press Delete again to confirm" : "Delete all runs on this map   (Delete)";
    }

    void PageSettings(FLinearColor Accent)
    {
        TArray<int> Ids = SettingIds();
        SelSetting = Math::Max(0, Math::Min(SelSetting, Ids.Num() - 1));
        if (SelSetting < SettingScroll)
            SettingScroll = SelSetting;
        if (SelSetting >= SettingScroll + 19)
            SettingScroll = SelSetting - 18;
        SettingScroll = Math::Max(0, Math::Min(SettingScroll, Math::Max(0, Ids.Num() - 19)));
        Menu.SetLine(Menu.Left[0], "SETTINGS   (click or Enter to change, wheel scrolls)", Accent);
        for (int i = 0; i < 19 && SettingScroll + i < Ids.Num(); i++)
        {
            int K = SettingScroll + i;
            FString Mark = K == SelSetting ? ">" : " ";
            FLinearColor C = K == SelSetting ? Accent : VhrWhite();
            if (Ids[K] >= 20 && Ids[K] <= 28 && Ids[K] != 27 && K != SelSetting)
                C = FLinearColor(0.8, 0.8, 0.84, 1);
            if (Ids[K] == 7 && bConfirmWipe)
                C = VhrRed();
            FString Item = SettingLabel(Ids[K]);
            Menu.SetLine(Menu.Left[i + 1], f"{Mark} {Item}", C);
        }
        int GateCount = Data.Routes[Data.Active].Gates.Num();
        int MarkerCount = Markers.Num();
        int DotCount = RingDots.Num();
        FString MeshState = (CylinderMesh != nullptr && SphereMesh != nullptr) ? "ok" : "MISSING";
        Menu.SetLine(Menu.Left[20], f"Checkpoints {GateCount}   markers placed {MarkerCount}   radius dots {DotCount}   meshes {MeshState}", VhrGrey());
        Menu.SetLine(Menu.Left[21], "Your data is saved in VHOLUME/Saved/SaveGames as VhRoutesV4_<map>.sav", VhrGrey());

        Menu.SetLine(Menu.Right[0], "KEYS", Accent);
        TArray<FString> Keys;
        Keys.Add(Pad(KeyName(Settings.KeyMenu), 14) + "open / close this menu");
        Keys.Add("Backspace     close this menu");
        Keys.Add("1-5 / Tab     switch page");
        Keys.Add("During play: " + KeyName(Settings.KeyMenu) + " menu, " + KeyName(Settings.KeyTrial) + " time trial,");
        Keys.Add("Shift+" + KeyName(Settings.KeyCorner) + " corner view. Keys: Settings.");
        Keys.Add("Mouse: click tabs, rows and buttons; wheel scrolls");
        Keys.Add("RUNS      sort, notes, compare, replay");
        Keys.Add("MAP       checkpoints and routes (R, N)");
        Keys.Add("STATS     progress, spread, all finishes");
        Keys.Add("ALL       everything on one page");
        Keys.Add("");
        Keys.Add("In the menu: arrows, Enter,");
        Keys.Add("Delete, Insert, Home; Shift = x10");
        for (int i = 0; i < Keys.Num(); i++)
            Menu.SetLine(Menu.Right[1 + i], Keys[i], VhrWhite());
        Menu.SetLine(Menu.Footer, "Up / Down  select      Enter, Left / Right  change", VhrGrey());
        Menu.SetLine(Menu.Footer2, "Number keys or Tab  pages      F6 / Backspace  close", VhrGrey());
    }

    FString OnOff(bool b)
    {
        return b ? "On" : "Off";
    }

    // =========================================================================== formatting

    int Ms(float64 Seconds)
    {
        return Math::FloorToInt(Seconds * 1000.0 + 0.5);
    }

    FString TimeText(float64 Seconds)
    {
        int Rem = Ms(Seconds);
        int M = Math::FloorToInt(Rem / 60000.0);
        Rem -= M * 60000;
        int S = Math::FloorToInt(Rem / 1000.0);
        int Milli = Rem - S * 1000;
        FString MS = Milli < 10 ? f"00{Milli}" : (Milli < 100 ? f"0{Milli}" : f"{Milli}");
        FString SS = S < 10 ? f"0{S}" : f"{S}";
        return f"{M}:{SS}.{MS}";
    }

    FString SecondsText(float64 Seconds)
    {
        int Rem = Ms(Seconds);
        int S = Math::FloorToInt(Rem / 1000.0);
        int Milli = Rem - S * 1000;
        FString MS = Milli < 10 ? f"00{Milli}" : (Milli < 100 ? f"0{Milli}" : f"{Milli}");
        return f"{S}.{MS}s";
    }

    FString SignedTime(float64 D)
    {
        int Rem = Ms(Math::Abs(D));
        int S = Math::FloorToInt(Rem / 1000.0);
        int Milli = Rem - S * 1000;
        FString MS = Milli < 10 ? f"00{Milli}" : (Milli < 100 ? f"0{Milli}" : f"{Milli}");
        FString Sign = D < 0 ? "-" : "+";
        return f"{Sign}{S}.{MS}";
    }
}
