// kit-version: 4
// Shared mod hub kit: one icon on the main menu and a hub window for every installed mod.
// Mods describe themselves when they register (name, version, info, actions); this file names no mod.

const int MU_KIT_VERSION = 4;
const int MU_MAX_ACTIONS = 4;
const int MU_LIST_MAX = 10;
const int MU_NUDGE_STEP = 4;
const int MU_NUDGE_LIMIT = 300;
const float MU_MENU_W = 960;
const float MU_MENU_H = 580;
const float MU_ICON_X = 28;
const float MU_ICON_UP = 131;
const float MU_ICON_W = 160;
const float MU_ICON_H = 72;
const float MU_ROW_X = 28;
const float MU_ROW_Y = 100;
const float MU_ROW_W = 220;
const float MU_ROW_H = 36;
const float MU_ROW_STEP = 40;
const float MU_ACT_X = 282;
const float MU_ACT_Y = 198;
const float MU_ACT_W = 300;
const float MU_ACT_H = 36;
const float MU_ACT_STEP = 44;

FLinearColor MuGold() { return FLinearColor(1, 0.72, 0.15, 1); }
FLinearColor MuWhite() { return FLinearColor(0.92, 0.92, 0.92, 1); }
FLinearColor MuGrey() { return FLinearColor(0.55, 0.55, 0.58, 1); }

// Hub settings shared by every mod, saved in slot "ModHubSettings".
UCLASS()
class UModHubSave : USaveGame
{
    UPROPERTY()
    bool bShowIcon = true;
    UPROPERTY()
    TArray<FString> OffMods;
    UPROPERTY()
    int IconNudgeX = 0;
    UPROPERTY()
    int IconNudgeY = 0;
}

UModHubSave MuLoadSave()
{
    UModHubSave S = Cast<UModHubSave>(Gameplay::LoadGameFromSlot("ModHubSettings", 0));
    if (S == nullptr)
        S = Cast<UModHubSave>(Gameplay::CreateSaveGameObject(UModHubSave::StaticClass()));
    return S;
}

void MuStoreSave(UModHubSave S)
{
    if (S != nullptr)
        Gameplay::SaveGameToSlot(S, "ModHubSettings", 0);
}

// Bottom-left icon drawn from white rects: a tapered cup outline, a lid line and a bent straw.
UCLASS()
class UModHubIcon : UUserWidget
{
    UModHubSubsystem Owner;
    UCanvasPanel Root;
    UCanvasPanel Box;
    TArray<UImage> Parts;
    UButton Hit;
    UTextBlock Tip;
    UImage TipBg;
    bool bBuilt = false;

    UFUNCTION(BlueprintOverride)
    void Tick(FGeometry MyGeometry, float InDeltaTime)
    {
        if (!bBuilt || Hit == nullptr)
            return;
        bool bHover = Hit.IsHovered();
        FLinearColor C = bHover ? FLinearColor(1, 1, 1, 1) : FLinearColor(1, 1, 1, 0.82);
        for (int i = 0; i < Parts.Num(); i++)
        {
            if (Parts[i] != nullptr)
                Parts[i].SetColorAndOpacity(C);
        }
        ESlateVisibility TipVis = bHover ? ESlateVisibility::HitTestInvisible : ESlateVisibility::Collapsed;
        if (Tip != nullptr)
            Tip.SetVisibility(TipVis);
        if (TipBg != nullptr)
            TipBg.SetVisibility(TipVis);
    }

    FSlateFontInfo MuFindFont()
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
                    return T.Font;
            }
        }
        UTextBlock Fallback = Cast<UTextBlock>(ConstructWidget(TSubclassOf<UWidget>(UTextBlock::StaticClass())));
        return Fallback.Font;
    }

    UImage MuPart(float X, float Y, float W, float H)
    {
        UImage I = Cast<UImage>(ConstructWidget(TSubclassOf<UWidget>(UImage::StaticClass())));
        I.SetColorAndOpacity(FLinearColor(1, 1, 1, 0.82));
        UCanvasPanelSlot S = Box.AddChildToCanvas(I);
        S.SetPosition(FVector2D(X, Y));
        S.SetSize(FVector2D(W, H));
        Parts.Add(I);
        return I;
    }

    void MuBuild()
    {
        if (bBuilt)
            return;
        Root = Cast<UCanvasPanel>(ConstructWidget(TSubclassOf<UWidget>(UCanvasPanel::StaticClass())));
        SetRootWidget(Root);
        Box = Cast<UCanvasPanel>(ConstructWidget(TSubclassOf<UWidget>(UCanvasPanel::StaticClass())));
        UCanvasPanelSlot BS = Root.AddChildToCanvas(Box);
        FAnchors A;
        A.Minimum = FVector2D(0, 1);
        A.Maximum = FVector2D(0, 1);
        BS.SetAnchors(A);
        BS.SetAlignment(FVector2D(0, 0));
        BS.SetSize(FVector2D(MU_ICON_W, MU_ICON_H));
        BS.SetPosition(FVector2D(MU_ICON_X, -MU_ICON_UP));

        // Tapered cup outline: wide top edge, stepped slanted sides, narrower bottom edge, lid line.
        MuPart(14, 18, 44, 3);
        MuPart(18, 66, 36, 3);
        MuPart(15, 29, 42, 3);
        for (int i = 0; i < 8; i++)
        {
            float T = i / 7.0;
            float Y = 18.0 + i * 6.0;
            float LX = 14.0 + 4.0 * T;
            float RX = 58.0 - 4.0 * T;
            MuPart(LX, Y, 3, 7);
            MuPart(RX - 3, Y, 3, 7);
        }
        // Bent straw: upright piece, then a short horizontal piece to the right at the top.
        MuPart(42, 6, 3, 15);
        MuPart(42, 6, 16, 3);

        FSlateFontInfo Font = MuFindFont();
        Font.Size = 12;

        TipBg = Cast<UImage>(ConstructWidget(TSubclassOf<UWidget>(UImage::StaticClass())));
        TipBg.SetColorAndOpacity(FLinearColor(0.025, 0.027, 0.034, 0.9));
        UCanvasPanelSlot TBS = Box.AddChildToCanvas(TipBg);
        TBS.SetPosition(FVector2D(78, 22));
        TBS.SetSize(FVector2D(58, 24));
        TipBg.SetVisibility(ESlateVisibility::Collapsed);

        Tip = Cast<UTextBlock>(ConstructWidget(TSubclassOf<UWidget>(UTextBlock::StaticClass())));
        Tip.SetFont(Font);
        Tip.SetText(FText::FromString("Mods"));
        Tip.SetColorAndOpacity(FSlateColor(MuWhite()));
        Tip.SetShadowOffset(FVector2D(1, 1));
        Tip.SetShadowColorAndOpacity(FLinearColor(0, 0, 0, 0.7));
        UCanvasPanelSlot TS = Box.AddChildToCanvas(Tip);
        TS.SetPosition(FVector2D(86, 26));
        TS.SetAutoSize(true);
        Tip.SetVisibility(ESlateVisibility::Collapsed);

        Hit = Cast<UButton>(ConstructWidget(TSubclassOf<UWidget>(UButton::StaticClass())));
        Hit.SetBackgroundColor(FLinearColor(0, 0, 0, 0));
        Hit.SetColorAndOpacity(FLinearColor(1, 1, 1, 0));
        UCanvasPanelSlot HS = Box.AddChildToCanvas(Hit);
        HS.SetPosition(FVector2D(0, 0));
        HS.SetSize(FVector2D(72, 72));
        if (Owner != nullptr)
            Hit.OnClicked.AddUFunction(Owner, n"MuOnIconClicked");
        Hit.IsFocusable = false;

        SetVisibility(ESlateVisibility::SelfHitTestInvisible);
        bBuilt = true;
        MuApplyLayout();
    }

    void MuApplyLayout()
    {
        if (!bBuilt || Owner == nullptr)
            return;
        UModHubSave C = Owner.MuSettings();
        int NX = 0;
        int NY = 0;
        if (C != nullptr)
        {
            NX = C.IconNudgeX;
            NY = C.IconNudgeY;
        }
        UCanvasPanelSlot S = Cast<UCanvasPanelSlot>(Box.Slot);
        if (S != nullptr)
            S.SetPosition(FVector2D(MU_ICON_X + NX, -MU_ICON_UP + NY));
    }
}

// Centered hub window: left list (installed mods + Settings), right details, actions and toggles.
UCLASS()
class UModHubMenu : UUserWidget
{
    UModHubSubsystem Owner;
    UCanvasPanel Root;
    UCanvasPanel Panel;
    FSlateFontInfo BaseFont;
    bool bBuilt = false;

    UTextBlock ListHead;
    TArray<UTextBlock> ListTexts;
    TArray<UImage> ListBg;
    TArray<UButton> ListHits;

    UTextBlock DetailTitle;
    UTextBlock DetailSub;
    UTextBlock DetailInfo;
    UTextBlock StatusTx;
    UTextBlock KitVersionTx;

    TArray<UImage> ActBg;
    TArray<UTextBlock> ActLabels;
    TArray<UTextBlock> ActHints;
    TArray<UButton> ActionHits;

    UImage ToggleBg;
    UTextBlock ToggleLabel;
    UButton ToggleHit;
    UImage UninstallBg;
    UTextBlock UninstallLabel;
    UButton UninstallHit;

    UTextBlock ShowValue;
    UTextBlock NudgeXValue;
    UTextBlock NudgeYValue;

    TArray<UWidget> ModPage;
    TArray<UWidget> SettingsPage;
    TArray<FString> RowKeys;

    FString SelectedKey;
    FString ConfirmKey;
    FString StatusMsg;
    int HoverRow = -1;

    UFUNCTION(BlueprintOverride)
    void Tick(FGeometry MyGeometry, float InDeltaTime)
    {
        if (!bBuilt || Owner == nullptr || !Owner.bMenuOpen)
            return;
        APlayerController PC = Gameplay::GetPlayerController(0);
        if (PC != nullptr && PC.WasInputKeyJustPressed(EKeys::Escape))
            Owner.MuCloseMenu();
        int NewHover = -1;
        for (int r = 0; r < RowKeys.Num() && r < ListHits.Num(); r++)
        {
            if (ListHits[r] != nullptr && RowKeys[r] != SelectedKey && ListHits[r].IsHovered())
                NewHover = r;
        }
        if (NewHover != HoverRow)
        {
            HoverRow = NewHover;
            for (int r = 0; r < RowKeys.Num() && r < ListBg.Num(); r++)
            {
                if (ListBg[r] == nullptr)
                    continue;
                bool bSel = RowKeys[r] == SelectedKey;
                bool bHov = r == HoverRow;
                ListBg[r].SetColorAndOpacity(bSel ? FLinearColor(1, 0.78, 0.2, 0.18) : FLinearColor(1, 1, 1, bHov ? 0.09 : 0.04));
            }
        }
    }

    FSlateFontInfo MuFindFont()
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
                    return T.Font;
            }
        }
        UTextBlock Fallback = Cast<UTextBlock>(ConstructWidget(TSubclassOf<UWidget>(UTextBlock::StaticClass())));
        return Fallback.Font;
    }

    UImage MuRect(FLinearColor C, float X, float Y, float W, float H)
    {
        UImage Img = Cast<UImage>(ConstructWidget(TSubclassOf<UWidget>(UImage::StaticClass())));
        Img.SetColorAndOpacity(C);
        UCanvasPanelSlot S = Panel.AddChildToCanvas(Img);
        S.SetPosition(FVector2D(X, Y));
        S.SetSize(FVector2D(W, H));
        return Img;
    }

    UTextBlock MuText(FString V, int Size, FLinearColor C, float X, float Y)
    {
        UTextBlock T = Cast<UTextBlock>(ConstructWidget(TSubclassOf<UWidget>(UTextBlock::StaticClass())));
        FSlateFontInfo Font = BaseFont;
        Font.Size = Size;
        T.SetFont(Font);
        T.SetColorAndOpacity(FSlateColor(C));
        T.SetShadowOffset(FVector2D(1, 1));
        T.SetShadowColorAndOpacity(FLinearColor(0, 0, 0, 0.7));
        T.SetText(FText::FromString(V));
        UCanvasPanelSlot S = Panel.AddChildToCanvas(T);
        S.SetPosition(FVector2D(X, Y));
        S.SetAutoSize(true);
        return T;
    }

    UButton MuHit(FName Fn, float X, float Y, float W, float H)
    {
        UButton B = Cast<UButton>(ConstructWidget(TSubclassOf<UWidget>(UButton::StaticClass())));
        B.SetBackgroundColor(FLinearColor(0, 0, 0, 0));
        B.SetColorAndOpacity(FLinearColor(1, 1, 1, 0));
        UCanvasPanelSlot S = Panel.AddChildToCanvas(B);
        S.SetPosition(FVector2D(X, Y));
        S.SetSize(FVector2D(W, H));
        B.OnClicked.AddUFunction(this, Fn);
        B.IsFocusable = false;
        return B;
    }

    void MuBuild()
    {
        if (bBuilt)
            return;
        Root = Cast<UCanvasPanel>(ConstructWidget(TSubclassOf<UWidget>(UCanvasPanel::StaticClass())));
        SetRootWidget(Root);
        BaseFont = MuFindFont();
        Panel = Cast<UCanvasPanel>(ConstructWidget(TSubclassOf<UWidget>(UCanvasPanel::StaticClass())));
        UCanvasPanelSlot PS = Root.AddChildToCanvas(Panel);
        FAnchors Mid;
        Mid.Minimum = FVector2D(0.5, 0.5);
        Mid.Maximum = FVector2D(0.5, 0.5);
        PS.SetAnchors(Mid);
        PS.SetAlignment(FVector2D(0.5, 0.5));
        PS.SetPosition(FVector2D(0, 0));
        PS.SetSize(FVector2D(MU_MENU_W, MU_MENU_H));

        MuRect(FLinearColor(0.025, 0.027, 0.034, 0.94), 0, 0, MU_MENU_W, MU_MENU_H);
        UButton Block = Cast<UButton>(ConstructWidget(TSubclassOf<UWidget>(UButton::StaticClass())));
        Block.SetBackgroundColor(FLinearColor(0, 0, 0, 0));
        Block.SetColorAndOpacity(FLinearColor(1, 1, 1, 0));
        UCanvasPanelSlot BlS = Panel.AddChildToCanvas(Block);
        BlS.SetPosition(FVector2D(0, 0));
        BlS.SetSize(FVector2D(MU_MENU_W, MU_MENU_H));
        Block.IsFocusable = false;

        MuRect(MuGold(), 0, 0, MU_MENU_W, 4);
        MuText("MOD HUB", 22, MuGold(), 28, 14);
        MuText("Installed mods and shared settings", 11, MuGrey(), 30, 46);
        MuText("[ X ]", 14, MuGold(), MU_MENU_W - 80, 16);
        MuHit(n"MuOnClose", MU_MENU_W - 90, 10, 76, 34);
        MuRect(FLinearColor(1, 1, 1, 0.07), 20, 68, MU_MENU_W - 40, 1);

        // Left list
        MuRect(FLinearColor(1, 1, 1, 0.03), 20, 80, 236, 424);
        ListHead = MuText("Installed mods", 10, MuGrey(), 30, 84);
        for (int i = 0; i < MU_LIST_MAX; i++)
        {
            float Y = MU_ROW_Y + i * MU_ROW_STEP;
            ListBg.Add(MuRect(FLinearColor(1, 1, 1, 0.04), MU_ROW_X, Y, MU_ROW_W, MU_ROW_H));
            ListTexts.Add(MuText("", 13, MuWhite(), MU_ROW_X + 12, Y + 8));
        }
        TArray<FName> RowFns;
        RowFns.Add(n"MuOnRow0");
        RowFns.Add(n"MuOnRow1");
        RowFns.Add(n"MuOnRow2");
        RowFns.Add(n"MuOnRow3");
        RowFns.Add(n"MuOnRow4");
        RowFns.Add(n"MuOnRow5");
        RowFns.Add(n"MuOnRow6");
        RowFns.Add(n"MuOnRow7");
        RowFns.Add(n"MuOnRow8");
        RowFns.Add(n"MuOnRow9");
        for (int i = 0; i < MU_LIST_MAX; i++)
            ListHits.Add(MuHit(RowFns[i], MU_ROW_X, MU_ROW_Y + i * MU_ROW_STEP, MU_ROW_W, MU_ROW_H));

        // Right side shared lines
        MuRect(FLinearColor(1, 1, 1, 0.07), 266, 80, 1, 424);
        DetailTitle = MuText("", 20, MuGold(), 282, 80);
        DetailSub = MuText("", 11, MuGrey(), 282, 112);
        DetailInfo = MuText("", 12, MuWhite(), 282, 140);

        // Mod page: action slots, turn off/on and uninstall
        for (int i = 0; i < MU_MAX_ACTIONS; i++)
        {
            float Y = MU_ACT_Y + i * MU_ACT_STEP;
            UImage Bg = MuRect(FLinearColor(1, 0.78, 0.2, 0.14), MU_ACT_X, Y, MU_ACT_W, MU_ACT_H);
            UTextBlock Lb = MuText("", 13, MuWhite(), MU_ACT_X + 12, Y + 8);
            UTextBlock Ht = MuText("", 10, MuGrey(), MU_ACT_X + MU_ACT_W + 12, Y + 10);
            ActBg.Add(Bg);
            ActLabels.Add(Lb);
            ActHints.Add(Ht);
            ModPage.Add(Bg);
            ModPage.Add(Lb);
            ModPage.Add(Ht);
        }
        ToggleBg = MuRect(FLinearColor(1, 1, 1, 0.08), 282, 388, 220, 36);
        ToggleLabel = MuText("Turn off", 12, MuWhite(), 296, 397);
        ToggleHit = MuHit(n"MuOnToggleOff", 282, 388, 220, 36);
        ModPage.Add(ToggleBg);
        ModPage.Add(ToggleLabel);
        ModPage.Add(ToggleHit);
        UninstallBg = MuRect(FLinearColor(1, 1, 1, 0.08), 282, 432, 600, 36);
        UninstallLabel = MuText("Uninstall", 11, MuWhite(), 296, 441);
        UninstallHit = MuHit(n"MuOnUninstall", 282, 432, 600, 36);
        ModPage.Add(UninstallBg);
        ModPage.Add(UninstallLabel);
        ModPage.Add(UninstallHit);

        // Settings page
        UTextBlock ShowLabel = MuText("Mods icon (always shown)", 12, MuWhite(), 282, 202);
        UImage ShowBg = MuRect(FLinearColor(1, 1, 1, 0.08), 720, 194, 110, 32);
        ShowValue = MuText("On", 12, MuWhite(), 750, 201);
        UButton ShowHit = MuHit(n"MuOnShowIcon", 720, 194, 110, 32);
        SettingsPage.Add(ShowLabel);
        SettingsPage.Add(ShowBg);
        SettingsPage.Add(ShowValue);
        SettingsPage.Add(ShowHit);

        UTextBlock NudgeXLabel = MuText("Move icon left / right", 12, MuWhite(), 282, 250);
        UImage NXMBg = MuRect(FLinearColor(1, 1, 1, 0.08), 700, 242, 34, 32);
        UTextBlock NXMLb = MuText("-", 14, MuGold(), 713, 247);
        UButton NXMHit = MuHit(n"MuOnNudgeXM", 700, 242, 34, 32);
        NudgeXValue = MuText("0", 12, MuWhite(), 748, 250);
        UImage NXPBg = MuRect(FLinearColor(1, 1, 1, 0.08), 800, 242, 34, 32);
        UTextBlock NXPLb = MuText("+", 14, MuGold(), 812, 247);
        UButton NXPHit = MuHit(n"MuOnNudgeXP", 800, 242, 34, 32);
        SettingsPage.Add(NudgeXLabel);
        SettingsPage.Add(NXMBg);
        SettingsPage.Add(NXMLb);
        SettingsPage.Add(NXMHit);
        SettingsPage.Add(NudgeXValue);
        SettingsPage.Add(NXPBg);
        SettingsPage.Add(NXPLb);
        SettingsPage.Add(NXPHit);

        UTextBlock NudgeYLabel = MuText("Move icon up / down", 12, MuWhite(), 282, 298);
        UImage NYMBg = MuRect(FLinearColor(1, 1, 1, 0.08), 700, 290, 34, 32);
        UTextBlock NYMLb = MuText("-", 14, MuGold(), 713, 295);
        UButton NYMHit = MuHit(n"MuOnNudgeYM", 700, 290, 34, 32);
        NudgeYValue = MuText("0", 12, MuWhite(), 748, 298);
        UImage NYPBg = MuRect(FLinearColor(1, 1, 1, 0.08), 800, 290, 34, 32);
        UTextBlock NYPLb = MuText("+", 14, MuGold(), 812, 295);
        UButton NYPHit = MuHit(n"MuOnNudgeYP", 800, 290, 34, 32);
        SettingsPage.Add(NudgeYLabel);
        SettingsPage.Add(NYMBg);
        SettingsPage.Add(NYMLb);
        SettingsPage.Add(NYMHit);
        SettingsPage.Add(NudgeYValue);
        SettingsPage.Add(NYPBg);
        SettingsPage.Add(NYPLb);
        SettingsPage.Add(NYPHit);

        UTextBlock NudgeNote = MuText("X: + moves right, Y: + moves down.", 10, MuGrey(), 282, 342);
        SettingsPage.Add(NudgeNote);

        UImage ResetBg = MuRect(FLinearColor(1, 1, 1, 0.08), 282, 382, 240, 36);
        UTextBlock ResetLabel = MuText("Reset hub settings", 12, MuWhite(), 296, 391);
        UButton ResetHit = MuHit(n"MuOnResetHub", 282, 382, 240, 36);
        KitVersionTx = MuText("Hub kit version 1", 11, MuGrey(), 282, 434);
        SettingsPage.Add(ResetBg);
        SettingsPage.Add(ResetLabel);
        SettingsPage.Add(ResetHit);
        SettingsPage.Add(KitVersionTx);

        StatusTx = MuText("", 10, MuGrey(), 282, 478);
        MuRect(FLinearColor(1, 1, 1, 0.07), 20, 516, MU_MENU_W - 40, 1);
        MuText("Esc or [ X ] closes", 10, MuGrey(), 30, 532);
        bBuilt = true;
    }

    void MuShow()
    {
        if (!bBuilt)
            MuBuild();
        ConfirmKey = "";
        StatusMsg = "";
        MuRefresh();
        SetVisibility(ESlateVisibility::Visible);
    }

    void MuRefresh()
    {
        if (!bBuilt || Owner == nullptr)
            return;
        int ModCount = Owner.ModIds.Num();
        RowKeys.Empty();
        int Shown = ModCount;
        if (Shown > MU_LIST_MAX - 1)
            Shown = MU_LIST_MAX - 1;
        for (int i = 0; i < Shown; i++)
            RowKeys.Add(Owner.ModIds[i]);
        RowKeys.Add("@settings");
        if (SelectedKey.Len() == 0 || RowKeys.FindIndex(SelectedKey) < 0)
        {
            if (ModCount > 0)
                SelectedKey = Owner.ModIds[0];
            else
                SelectedKey = "@settings";
        }
        HoverRow = -1;
        if (ModCount > 0)
            ListHead.SetText(FText::FromString("Installed mods"));
        else
            ListHead.SetText(FText::FromString("No mods registered"));
        for (int r = 0; r < MU_LIST_MAX; r++)
        {
            bool bUsed = r < RowKeys.Num();
            if (r < ListTexts.Num() && ListTexts[r] != nullptr)
            {
                if (bUsed)
                {
                    FString Key = RowKeys[r];
                    FString Label = "Settings";
                    if (Key != "@settings")
                    {
                        int Ix = Owner.ModIds.FindIndex(Key);
                        if (Ix >= 0)
                        {
                            Label = Owner.ModTitles[Ix];
                            if (Owner.MuIsOff(Key))
                                Label += "  (off)";
                        }
                    }
                    ListTexts[r].SetText(FText::FromString(Label));
                    ListTexts[r].SetColorAndOpacity(FSlateColor(Key == SelectedKey ? MuGold() : MuWhite()));
                }
                else
                    ListTexts[r].SetText(FText::FromString(""));
                ListTexts[r].SetVisibility(bUsed ? ESlateVisibility::Visible : ESlateVisibility::Collapsed);
            }
            if (r < ListBg.Num() && ListBg[r] != nullptr)
            {
                if (bUsed)
                    ListBg[r].SetColorAndOpacity(RowKeys[r] == SelectedKey ? FLinearColor(1, 0.78, 0.2, 0.18) : FLinearColor(1, 1, 1, 0.04));
                ListBg[r].SetVisibility(bUsed ? ESlateVisibility::Visible : ESlateVisibility::Collapsed);
            }
            if (r < ListHits.Num() && ListHits[r] != nullptr)
                ListHits[r].SetVisibility(bUsed ? ESlateVisibility::Visible : ESlateVisibility::Collapsed);
        }
        for (int i = 0; i < ActionHits.Num(); i++)
        {
            if (ActionHits[i] != nullptr)
                ActionHits[i].RemoveFromParent();
        }
        ActionHits.Empty();
        bool bSettings = SelectedKey == "@settings";
        for (int i = 0; i < ModPage.Num(); i++)
        {
            if (ModPage[i] != nullptr)
                ModPage[i].SetVisibility(bSettings ? ESlateVisibility::Collapsed : ESlateVisibility::Visible);
        }
        for (int i = 0; i < SettingsPage.Num(); i++)
        {
            if (SettingsPage[i] != nullptr)
                SettingsPage[i].SetVisibility(bSettings ? ESlateVisibility::Visible : ESlateVisibility::Collapsed);
        }
        if (bSettings)
            MuRefreshSettings();
        else
            MuRefreshMod();
    }

    void MuRefreshMod()
    {
        int Ix = Owner.ModIds.FindIndex(SelectedKey);
        if (Ix < 0)
            return;
        DetailTitle.SetText(FText::FromString(Owner.ModTitles[Ix]));
        FString Ver = Owner.ModVersions[Ix];
        FString Sub = "Version " + Ver;
        bool bOff = Owner.MuIsOff(SelectedKey);
        if (bOff)
            Sub += "   |   Turned off";
        DetailSub.SetText(FText::FromString(Sub));
        DetailInfo.SetText(FText::FromString(Owner.ModInfos[Ix]));

        TArray<int> Acts;
        for (int i = 0; i < Owner.ActionOwners.Num() && Acts.Num() < MU_MAX_ACTIONS; i++)
        {
            if (Owner.ActionOwners[i] == Ix)
                Acts.Add(i);
        }
        UObject Tg = Owner.ModTargets[Ix];
        for (int s = 0; s < MU_MAX_ACTIONS; s++)
        {
            if (s >= ActBg.Num() || s >= ActLabels.Num() || s >= ActHints.Num())
                continue;
            bool bOn = s < Acts.Num();
            if (!bOn)
            {
                ActBg[s].SetVisibility(ESlateVisibility::Collapsed);
                ActLabels[s].SetVisibility(ESlateVisibility::Collapsed);
                ActHints[s].SetVisibility(ESlateVisibility::Collapsed);
                ActLabels[s].SetText(FText::FromString(""));
                ActHints[s].SetText(FText::FromString(""));
                continue;
            }
            ActBg[s].SetVisibility(ESlateVisibility::Visible);
            ActLabels[s].SetVisibility(ESlateVisibility::Visible);
            ActHints[s].SetVisibility(ESlateVisibility::Visible);
            int Ai = Acts[s];
            ActLabels[s].SetText(FText::FromString(Owner.ActionLabels[Ai]));
            ActHints[s].SetText(FText::FromString(Owner.ActionHints[Ai]));
            if (Tg != nullptr)
            {
                UButton B = Cast<UButton>(ConstructWidget(TSubclassOf<UWidget>(UButton::StaticClass())));
                B.SetBackgroundColor(FLinearColor(0, 0, 0, 0));
                B.SetColorAndOpacity(FLinearColor(1, 1, 1, 0));
                UCanvasPanelSlot S = Panel.AddChildToCanvas(B);
                S.SetPosition(FVector2D(MU_ACT_X, MU_ACT_Y + s * MU_ACT_STEP));
                S.SetSize(FVector2D(MU_ACT_W, MU_ACT_H));
                B.OnClicked.AddUFunction(Tg, Owner.ActionFuncs[Ai]);
                B.IsFocusable = false;
                ActionHits.Add(B);
            }
        }
        ToggleBg.SetVisibility(ESlateVisibility::Visible);
        ToggleLabel.SetVisibility(ESlateVisibility::Visible);
        ToggleHit.SetVisibility(ESlateVisibility::Visible);
        ToggleLabel.SetText(FText::FromString(bOff ? "Turn on" : "Turn off"));
        UninstallBg.SetVisibility(ESlateVisibility::Visible);
        UninstallLabel.SetVisibility(ESlateVisibility::Visible);
        UninstallHit.SetVisibility(ESlateVisibility::Visible);
        if (ConfirmKey == SelectedKey)
            UninstallLabel.SetText(FText::FromString("Click again to uninstall (closes the game)"));
        else
            UninstallLabel.SetText(FText::FromString("Uninstall"));
        if (StatusMsg.Len() > 0)
            StatusTx.SetText(FText::FromString(StatusMsg));
        else
            StatusTx.SetText(FText::FromString("Turn off changes take effect after a restart."));
    }

    void MuRefreshSettings()
    {
        if (Owner == nullptr)
            return;
        DetailTitle.SetText(FText::FromString("Settings"));
        DetailSub.SetText(FText::FromString("Shared hub settings"));
        DetailInfo.SetText(FText::FromString("These settings sit in the hub and apply to every mod."));
        UModHubSave C = Owner.MuSettings();
        bool bShow = true;
        int NX = 0;
        int NY = 0;
        if (C != nullptr)
        {
            bShow = C.bShowIcon;
            NX = C.IconNudgeX;
            NY = C.IconNudgeY;
        }
        ShowValue.SetText(FText::FromString(bShow ? "On" : "Off"));
        NudgeXValue.SetText(FText::FromString(f"{NX}"));
        NudgeYValue.SetText(FText::FromString(f"{NY}"));
        int KV = MU_KIT_VERSION;
        KitVersionTx.SetText(FText::FromString(f"Hub kit version {KV}"));
        if (StatusMsg.Len() > 0)
            StatusTx.SetText(FText::FromString(StatusMsg));
        else
            StatusTx.SetText(FText::FromString("Reset puts the icon back and turns every mod back on."));
    }

    void MuNudge(int DX, int DY)
    {
        if (Owner == nullptr)
            return;
        UModHubSave C = Owner.MuSettings();
        if (C == nullptr)
            return;
        if (DX != 0)
            C.IconNudgeX = Math::Clamp(C.IconNudgeX + DX, -MU_NUDGE_LIMIT, MU_NUDGE_LIMIT);
        if (DY != 0)
            C.IconNudgeY = Math::Clamp(C.IconNudgeY + DY, -MU_NUDGE_LIMIT, MU_NUDGE_LIMIT);
        Owner.MuSaveSettings();
        Owner.MuApplyIcon();
        StatusMsg = "Icon position saved.";
        MuRefresh();
    }

    void MuSelect(int R)
    {
        if (R < 0 || R >= RowKeys.Num())
            return;
        SelectedKey = RowKeys[R];
        ConfirmKey = "";
        StatusMsg = "";
        MuRefresh();
    }

    UFUNCTION() void MuOnRow0() { MuSelect(0); }
    UFUNCTION() void MuOnRow1() { MuSelect(1); }
    UFUNCTION() void MuOnRow2() { MuSelect(2); }
    UFUNCTION() void MuOnRow3() { MuSelect(3); }
    UFUNCTION() void MuOnRow4() { MuSelect(4); }
    UFUNCTION() void MuOnRow5() { MuSelect(5); }
    UFUNCTION() void MuOnRow6() { MuSelect(6); }
    UFUNCTION() void MuOnRow7() { MuSelect(7); }
    UFUNCTION() void MuOnRow8() { MuSelect(8); }
    UFUNCTION() void MuOnRow9() { MuSelect(9); }

    UFUNCTION()
    void MuOnClose()
    {
        if (Owner != nullptr)
            Owner.MuCloseMenu();
    }

    UFUNCTION()
    void MuOnToggleOff()
    {
        if (Owner == nullptr || SelectedKey == "@settings")
            return;
        if (Owner.ModIds.FindIndex(SelectedKey) < 0)
            return;
        bool bOff = Owner.MuIsOff(SelectedKey);
        Owner.MuSetOff(SelectedKey, !bOff);
        ConfirmKey = "";
        if (bOff)
            StatusMsg = "Turned back on. Takes effect after a restart.";
        else
            StatusMsg = "Turned off. Takes effect after a restart.";
        MuRefresh();
    }

    UFUNCTION()
    void MuOnUninstall()
    {
        if (Owner == nullptr || SelectedKey == "@settings")
            return;
        if (Owner.ModIds.FindIndex(SelectedKey) < 0)
            return;
        if (ConfirmKey != SelectedKey)
        {
            ConfirmKey = SelectedKey;
            StatusMsg = "";
            MuRefresh();
            return;
        }
        FString Path = FPaths::ProjectSavedDir() + "VHOLUME-Mods/Remove-" + SelectedKey + ".cmd";
        if (!FPaths::FileExists(Path))
        {
            ConfirmKey = "";
            StatusMsg = "Remove launcher not found";
            MuRefresh();
            return;
        }
        ConfirmKey = "";
        StatusMsg = "";
        MuRefresh();
        System::LaunchURL(Path);
        System::ExecuteConsoleCommand("quit");
    }

    UFUNCTION()
    void MuOnShowIcon()
    {
        if (Owner == nullptr)
            return;
        UModHubSave C = Owner.MuSettings();
        if (C == nullptr)
            return;
        C.bShowIcon = true;
        Owner.MuSaveSettings();
        Owner.MuApplyIcon();
        StatusMsg = "The icon always stays, it is the way back into this menu.";
        MuRefresh();
    }

    UFUNCTION() void MuOnNudgeXM() { MuNudge(-MU_NUDGE_STEP, 0); }
    UFUNCTION() void MuOnNudgeXP() { MuNudge(MU_NUDGE_STEP, 0); }
    UFUNCTION() void MuOnNudgeYM() { MuNudge(0, -MU_NUDGE_STEP); }
    UFUNCTION() void MuOnNudgeYP() { MuNudge(0, MU_NUDGE_STEP); }

    UFUNCTION()
    void MuOnResetHub()
    {
        if (Owner == nullptr)
            return;
        UModHubSave C = Owner.MuSettings();
        if (C == nullptr)
            return;
        C.bShowIcon = true;
        C.IconNudgeX = 0;
        C.IconNudgeY = 0;
        C.OffMods.Empty();
        Owner.MuSaveSettings();
        Owner.MuApplyIcon();
        StatusMsg = "Hub settings reset. All mods turn back on after a restart.";
        MuRefresh();
    }
}

UCLASS()
class UModHubSubsystem : UScriptWorldSubsystem
{
    UModHubSave Cfg;
    bool bMainMenuWorld = false;
    UModHubIcon Icon;
    UModHubMenu Menu;
    bool bMenuOpen = false;
    TArray<FString> ModIds;
    TArray<FString> ModTitles;
    TArray<FString> ModVersions;
    TArray<FString> ModInfos;
    TArray<UObject> ModTargets;
    TArray<FString> ActionIds;
    TArray<FString> ActionLabels;
    TArray<FString> ActionHints;
    TArray<FName> ActionFuncs;
    TArray<int> ActionOwners;

    UFUNCTION(BlueprintOverride)
    void OnWorldBeginPlay()
    {
        bMainMenuWorld = Gameplay::GetCurrentLevelName(true).Contains("MainMenu");
        MuSettings();
        if (!bMainMenuWorld)
            return;
        if (Cfg != nullptr && Cfg.bShowIcon)
            System::SetTimer(this, n"MuPollMainMenu", 0.5, true);
    }

    UModHubSave MuSettings()
    {
        if (Cfg == nullptr)
        {
            Cfg = MuLoadSave();
            if (Cfg != nullptr)
                Cfg.bShowIcon = true;    // the icon is the only way to the menu: never stay hidden (older saves may hold Off)
        }
        return Cfg;
    }

    void MuSaveSettings()
    {
        if (Cfg == nullptr)
            Cfg = MuLoadSave();
        MuStoreSave(Cfg);
    }

    void MuRegister(FString Id, FString Title, FString Version, FString Info, UObject Target)
    {
        if (Id.Len() == 0)
            return;
        int Ix = ModIds.FindIndex(Id);
        if (Ix >= 0)
        {
            ModTitles[Ix] = Title;
            ModVersions[Ix] = Version;
            ModInfos[Ix] = Info;
            ModTargets[Ix] = Target;
            return;
        }
        ModIds.Add(Id);
        ModTitles.Add(Title);
        ModVersions.Add(Version);
        ModInfos.Add(Info);
        ModTargets.Add(Target);
    }

    void MuAddAction(FString Id, FString ActionId, FString Label, FString Hint, FName Func)
    {
        if (Id.Len() == 0 || ActionId.Len() == 0)
            return;
        int ModIx = ModIds.FindIndex(Id);
        if (ModIx < 0)
            return;
        for (int i = 0; i < ActionOwners.Num(); i++)
        {
            if (ActionOwners[i] == ModIx && ActionIds[i] == ActionId)
            {
                ActionLabels[i] = Label;
                ActionHints[i] = Hint;
                ActionFuncs[i] = Func;
                return;
            }
        }
        int Count = 0;
        for (int i = 0; i < ActionOwners.Num(); i++)
        {
            if (ActionOwners[i] == ModIx)
                Count++;
        }
        if (Count >= MU_MAX_ACTIONS)
            return;
        ActionIds.Add(ActionId);
        ActionLabels.Add(Label);
        ActionHints.Add(Hint);
        ActionFuncs.Add(Func);
        ActionOwners.Add(ModIx);
    }

    bool MuIsOff(FString Id)
    {
        UModHubSave C = MuSettings();
        if (C == nullptr || Id.Len() == 0)
            return false;
        return C.OffMods.Contains(Id);
    }

    void MuSetOff(FString Id, bool bOff)
    {
        if (Id.Len() == 0)
            return;
        UModHubSave C = MuSettings();
        if (C == nullptr)
            return;
        bool bHas = C.OffMods.Contains(Id);
        if (bOff && !bHas)
            C.OffMods.Add(Id);
        if (!bOff && bHas)
            C.OffMods.Remove(Id);
        MuStoreSave(C);
    }

    void MuApplyIcon()
    {
        if (Icon == nullptr)
            return;
        UModHubSave C = MuSettings();
        bool bShow = true;
        if (C != nullptr)
            bShow = C.bShowIcon;
        Icon.SetVisibility(bShow ? ESlateVisibility::SelfHitTestInvisible : ESlateVisibility::Collapsed);
        if (bShow)
            Icon.MuApplyLayout();
    }

    UFUNCTION()
    void MuPollMainMenu()
    {
        if (Icon != nullptr || (Cfg != nullptr && !Cfg.bShowIcon))
        {
            System::ClearTimer(this, "MuPollMainMenu");
            return;
        }
        // The icon only exists when some installed mod has a main-menu entry that moved into the hub (an action).
        // Mods without a menu entry are still listed, but do not add an icon on their own.
        if (ActionIds.Num() == 0)
            return;
        TArray<UUserWidget> Menus;
        Widget::GetAllWidgetsOfClass(Menus, UUserWidget::StaticClass(), false);
        for (int i = 0; i < Menus.Num(); i++)
        {
            UUserWidget M = Menus[i];
            if (M == nullptr)
                continue;
            if (!M.GetClass().GetName().ToString().Contains("MainMenu"))
                continue;
            APlayerController PC = Gameplay::GetPlayerController(0);
            if (PC == nullptr)
                return;
            Icon = Cast<UModHubIcon>(WidgetBlueprint::CreateWidget(TSubclassOf<UUserWidget>(UModHubIcon::StaticClass()), PC));
            if (Icon == nullptr)
                return;
            Icon.Owner = this;
            Icon.MuBuild();
            Icon.AddToViewport(45);
            System::ClearTimer(this, "MuPollMainMenu");
            return;
        }
    }

    UFUNCTION()
    void MuOnIconClicked()
    {
        if (!bMenuOpen)
            MuOpenMenu();
    }

    void MuOpenMenu()
    {
        if (!bMainMenuWorld)
            return;
        if (Menu == nullptr)
        {
            APlayerController PC = Gameplay::GetPlayerController(0);
            if (PC == nullptr)
                return;
            Menu = Cast<UModHubMenu>(WidgetBlueprint::CreateWidget(TSubclassOf<UUserWidget>(UModHubMenu::StaticClass()), PC));
            if (Menu == nullptr)
                return;
            Menu.Owner = this;
            Menu.MuBuild();
            Menu.AddToViewport(70);
        }
        bMenuOpen = true;
        if (Menu != nullptr)
            Menu.MuShow();
    }

    void MuCloseMenu()
    {
        bMenuOpen = false;
        if (Menu != nullptr)
            Menu.SetVisibility(ESlateVisibility::Collapsed);
    }
}

void MuRegister(FString Id, FString Title, FString Version, FString Info, UObject Target)
{
    UModHubSubsystem H = UModHubSubsystem::Get();
    if (H != nullptr)
        H.MuRegister(Id, Title, Version, Info, Target);
}

void MuAddAction(FString Id, FString ActionId, FString Label, FString Hint, FName Func)
{
    UModHubSubsystem H = UModHubSubsystem::Get();
    if (H != nullptr)
        H.MuAddAction(Id, ActionId, Label, Hint, Func);
}

bool MuIsOff(FString Id)
{
    UModHubSubsystem H = UModHubSubsystem::Get();
    if (H == nullptr)
        return false;
    return H.MuIsOff(Id);
}

void MuSetOff(FString Id, bool bOff)
{
    UModHubSubsystem H = UModHubSubsystem::Get();
    if (H != nullptr)
        H.MuSetOff(Id, bOff);
}

void MuCloseMenu()
{
    UModHubSubsystem H = UModHubSubsystem::Get();
    if (H != nullptr)
        H.MuCloseMenu();
}

// ------------------------------------------------------------------ shared ghost index
// One index of ghost files already looked at, shared by every installed mod (one world subsystem, saved in
// slot "MuGhostIndex"). Rows are parallel arrays of simple types so the game and the hub's readers decode them.

const int MU_GHOST_INDEX_VERSION = 1;
const int MU_GHOST_TIER_KEPT = 0;        // GhostView/<map>
const int MU_GHOST_TIER_LOCAL = 1;       // Ghosts/... (your own ghosts, workshop local folders)
const int MU_GHOST_TIER_DOWNLOADED = 2;  // Ghosts/Downloaded
const int MU_GHOST_TIER_INBOX = 3;       // RoutebookGhosts/Inbox
const int MU_GHOST_TIER_OTHER = 4;

UCLASS()
class UMuGhostIndexSave : USaveGame
{
    UPROPERTY()
    int Version = 0;            // MU_GHOST_INDEX_VERSION; mismatch = rebuild
    UPROPERTY()
    TArray<FString> Paths;      // file path exactly as the game returned it
    UPROPERTY()
    TArray<int> Sizes;          // bytes, -1 when no size API is available
    UPROPERTY()
    TArray<FString> Maps;       // ghost metadata LevelName
    UPROPERTY()
    TArray<FString> RunIds;     // ghost identity: RunId when it has one, else the path first read
    UPROPERTY()
    TArray<FString> Players;    // ghost metadata PlayerName
    UPROPERTY()
    TArray<int> TimesMs;        // exact time in ms, -1 unknown
    UPROPERTY()
    TArray<int> Kept;           // 1 = loaded and watchable (frames >= 2), else 0
    UPROPERTY()
    TArray<int> Tiers;          // MU_GHOST_TIER_*
}

UCLASS()
class UMuGhostIndexSubsystem : UScriptWorldSubsystem
{
    UMuGhostIndexSave S;
    TMap<FString, int> RowOf;   // path -> row
    bool bLoaded = false;
    bool bDirty = false;
    int DirtyRows = 0;

    void MuEnsureLoaded()
    {
        if (bLoaded)
            return;
        bLoaded = true;
        S = Cast<UMuGhostIndexSave>(Gameplay::LoadGameFromSlot("MuGhostIndex", 0));
        if (S != nullptr && S.Version != MU_GHOST_INDEX_VERSION)
            S = nullptr;            // another format: rebuild from the files
        if (S == nullptr)
        {
            S = Cast<UMuGhostIndexSave>(Gameplay::CreateSaveGameObject(UMuGhostIndexSave::StaticClass()));
            if (S == nullptr)
                return;
            S.Version = MU_GHOST_INDEX_VERSION;
            bDirty = true;
            return;
        }
        // Parallel lists can be short (old or hand-edited saves) and files can be gone: keep only complete
        // rows whose file still exists.
        TArray<FString> KPaths;
        TArray<int> KSizes;
        TArray<FString> KMaps;
        TArray<FString> KRunIds;
        TArray<FString> KPlayers;
        TArray<int> KTimes;
        TArray<int> KKept;
        TArray<int> KTiers;
        for (int r = 0; r < S.Paths.Num(); r++)
        {
            if (r >= S.Sizes.Num() || r >= S.Maps.Num() || r >= S.RunIds.Num()
                || r >= S.Players.Num() || r >= S.TimesMs.Num() || r >= S.Kept.Num()
                || r >= S.Tiers.Num())
                continue;
            if (S.Paths[r].Len() == 0 || !FPaths::FileExists(S.Paths[r]))
                continue;
            int OldRow = -1;
            if (RowOf.Find(S.Paths[r], OldRow))
                continue;           // repeated path: keep the first row only
            RowOf.Add(S.Paths[r], KPaths.Num());
            KPaths.Add(S.Paths[r]);
            KSizes.Add(S.Sizes[r]);
            KMaps.Add(S.Maps[r]);
            KRunIds.Add(S.RunIds[r]);
            KPlayers.Add(S.Players[r]);
            KTimes.Add(S.TimesMs[r]);
            KKept.Add(S.Kept[r]);
            KTiers.Add(S.Tiers[r]);
        }
        if (KPaths.Num() != S.Paths.Num() || KSizes.Num() != S.Sizes.Num() || KMaps.Num() != S.Maps.Num()
            || KRunIds.Num() != S.RunIds.Num() || KPlayers.Num() != S.Players.Num()
            || KTimes.Num() != S.TimesMs.Num() || KKept.Num() != S.Kept.Num() || KTiers.Num() != S.Tiers.Num())
            bDirty = true;
        S.Paths = KPaths;
        S.Sizes = KSizes;
        S.Maps = KMaps;
        S.RunIds = KRunIds;
        S.Players = KPlayers;
        S.TimesMs = KTimes;
        S.Kept = KKept;
        S.Tiers = KTiers;
    }

    int MuCount()
    {
        MuEnsureLoaded();
        if (S == nullptr)
            return 0;
        return S.Paths.Num();
    }

    int MuFind(FString Path)
    {
        if (Path.Len() == 0)
            return -1;
        MuEnsureLoaded();
        if (S == nullptr)
            return -1;
        int Row = -1;
        if (!RowOf.Find(Path, Row))
            return -1;
        if (Row < 0 || Row >= S.Paths.Num())
            return -1;
        return Row;
    }

    bool MuHasFresh(FString Path, int Size)
    {
        int Row = MuFind(Path);
        if (Row < 0)
            return false;
        if (Size < 0)
            return true;            // path-only key
        int Have = Row < S.Sizes.Num() ? S.Sizes[Row] : -1;
        return Have >= 0 && Have == Size;
    }

    FString MuMapAt(int Row)
    {
        MuEnsureLoaded();
        if (S == nullptr || Row < 0 || Row >= S.Paths.Num() || Row >= S.Maps.Num())
            return "";
        return S.Maps[Row];
    }

    FString MuKeyAt(int Row)
    {
        MuEnsureLoaded();
        if (S == nullptr || Row < 0 || Row >= S.Paths.Num())
            return "";
        if (Row < S.RunIds.Num() && S.RunIds[Row].Len() > 0)
            return S.RunIds[Row];
        return S.Paths[Row];
    }

    FString MuPlayerAt(int Row)
    {
        MuEnsureLoaded();
        if (S == nullptr || Row < 0 || Row >= S.Paths.Num() || Row >= S.Players.Num())
            return "";
        return S.Players[Row];
    }

    int MuMsAt(int Row)
    {
        MuEnsureLoaded();
        if (S == nullptr || Row < 0 || Row >= S.Paths.Num() || Row >= S.TimesMs.Num())
            return -1;
        return S.TimesMs[Row];
    }

    bool MuKeptAt(int Row)
    {
        MuEnsureLoaded();
        if (S == nullptr || Row < 0 || Row >= S.Paths.Num() || Row >= S.Kept.Num())
            return false;
        return S.Kept[Row] != 0;
    }

    int MuTierAt(int Row)
    {
        MuEnsureLoaded();
        if (S == nullptr || Row < 0 || Row >= S.Paths.Num() || Row >= S.Tiers.Num())
            return -1;
        return S.Tiers[Row];
    }

    void MuMark(FString Path, int Size, int Tier, FString MapName, FString RunId, FString Player, int Ms, bool bKept)
    {
        if (Path.Len() == 0)
            return;
        MuEnsureLoaded();
        if (S == nullptr)
            return;
        int KeptVal = bKept ? 1 : 0;
        int Row = -1;
        if (!RowOf.Find(Path, Row))
            Row = -1;
        if (Row >= 0 && Row < S.Paths.Num())
        {
            int OldSize = Row < S.Sizes.Num() ? S.Sizes[Row] : -1;
            bool bReplaced = OldSize >= 0 && Size >= 0 && OldSize != Size;
            if (bReplaced)
            {
                // The file was replaced in place: reset that row and fill it again.
                if (Row < S.Sizes.Num()) S.Sizes[Row] = Size;
                if (Row < S.Maps.Num()) S.Maps[Row] = MapName;
                if (Row < S.RunIds.Num()) S.RunIds[Row] = RunId;
                if (Row < S.Players.Num()) S.Players[Row] = Player;
                if (Row < S.TimesMs.Num()) S.TimesMs[Row] = Ms;
                if (Row < S.Kept.Num()) S.Kept[Row] = KeptVal;
                if (Row < S.Tiers.Num()) S.Tiers[Row] = Tier;
            }
            else
            {
                if (Row < S.Sizes.Num() && Size >= 0) S.Sizes[Row] = Size;
                if (Row < S.Maps.Num() && MapName.Len() > 0) S.Maps[Row] = MapName;
                if (Row < S.RunIds.Num() && RunId.Len() > 0) S.RunIds[Row] = RunId;
                if (Row < S.Players.Num() && Player.Len() > 0) S.Players[Row] = Player;
                if (Row < S.TimesMs.Num() && Ms >= 0) S.TimesMs[Row] = Ms;
                if (Row < S.Kept.Num() && KeptVal != 0) S.Kept[Row] = 1;    // never downgrade kept true -> false
                if (Row < S.Tiers.Num()) S.Tiers[Row] = Tier;
            }
        }
        else
        {
            Row = S.Paths.Num();
            S.Paths.Add(Path);
            S.Sizes.Add(Size);
            S.Maps.Add(MapName);
            S.RunIds.Add(RunId);
            S.Players.Add(Player);
            S.TimesMs.Add(Ms);
            S.Kept.Add(KeptVal);
            S.Tiers.Add(Tier);
            RowOf.Add(Path, Row);
        }
        bDirty = true;
        DirtyRows++;
        if (DirtyRows >= 100)
            MuSaveNow();
    }

    void MuForget(FString Path)
    {
        if (Path.Len() == 0)
            return;
        MuEnsureLoaded();
        if (S == nullptr)
            return;
        int Row = -1;
        if (!RowOf.Find(Path, Row))
            return;
        if (Row < 0 || Row >= S.Paths.Num())
            return;
        if (Row < S.Kept.Num())
            S.Kept[Row] = 0;
        if (Row < S.Tiers.Num())
            S.Tiers[Row] = -1;
        bDirty = true;
        DirtyRows++;
        if (DirtyRows >= 100)
            MuSaveNow();
    }

    void MuSaveNow()
    {
        if (!bLoaded || S == nullptr || !bDirty)
            return;
        if (Gameplay::SaveGameToSlot(S, "MuGhostIndex", 0))
        {
            bDirty = false;
            DirtyRows = 0;
        }
    }
}

// Read/write wrappers: when the subsystem is missing every read is "not known" so callers parse as before.
int MuGhostIndexCount()
{
    UMuGhostIndexSubsystem H = UMuGhostIndexSubsystem::Get();
    if (H == nullptr)
        return 0;
    return H.MuCount();
}

int MuGhostIndexFind(FString Path)
{
    UMuGhostIndexSubsystem H = UMuGhostIndexSubsystem::Get();
    if (H == nullptr)
        return -1;
    return H.MuFind(Path);
}

bool MuGhostIndexHas(FString Path)
{
    UMuGhostIndexSubsystem H = UMuGhostIndexSubsystem::Get();
    if (H == nullptr)
        return false;
    return H.MuFind(Path) >= 0;
}

bool MuGhostIndexHasFresh(FString Path, int Size)
{
    UMuGhostIndexSubsystem H = UMuGhostIndexSubsystem::Get();
    if (H == nullptr)
        return false;
    return H.MuHasFresh(Path, Size);
}

FString MuGhostIndexMapAt(int Row)
{
    UMuGhostIndexSubsystem H = UMuGhostIndexSubsystem::Get();
    if (H == nullptr)
        return "";
    return H.MuMapAt(Row);
}

FString MuGhostIndexKeyAt(int Row)
{
    UMuGhostIndexSubsystem H = UMuGhostIndexSubsystem::Get();
    if (H == nullptr)
        return "";
    return H.MuKeyAt(Row);
}

FString MuGhostIndexPlayerAt(int Row)
{
    UMuGhostIndexSubsystem H = UMuGhostIndexSubsystem::Get();
    if (H == nullptr)
        return "";
    return H.MuPlayerAt(Row);
}

int MuGhostIndexMsAt(int Row)
{
    UMuGhostIndexSubsystem H = UMuGhostIndexSubsystem::Get();
    if (H == nullptr)
        return -1;
    return H.MuMsAt(Row);
}

bool MuGhostIndexKeptAt(int Row)
{
    UMuGhostIndexSubsystem H = UMuGhostIndexSubsystem::Get();
    if (H == nullptr)
        return false;
    return H.MuKeptAt(Row);
}

int MuGhostIndexTierAt(int Row)
{
    UMuGhostIndexSubsystem H = UMuGhostIndexSubsystem::Get();
    if (H == nullptr)
        return -1;
    return H.MuTierAt(Row);
}

void MuGhostIndexMark(FString Path, int Size, int Tier, FString MapName, FString RunId, FString Player, int Ms, bool bKept)
{
    UMuGhostIndexSubsystem H = UMuGhostIndexSubsystem::Get();
    if (H != nullptr)
        H.MuMark(Path, Size, Tier, MapName, RunId, Player, Ms, bKept);
}

void MuGhostIndexForget(FString Path)
{
    UMuGhostIndexSubsystem H = UMuGhostIndexSubsystem::Get();
    if (H != nullptr)
        H.MuForget(Path);
}

void MuGhostIndexFlush()
{
    UMuGhostIndexSubsystem H = UMuGhostIndexSubsystem::Get();
    if (H != nullptr)
        H.MuSaveNow();
}
