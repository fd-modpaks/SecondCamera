class USecondCameraOverlayWidget : UUserWidget
{
    UPROPERTY() UCanvasPanel Canvas;
    UPROPERTY() UCanvasPanel Toolbar;
    UPROPERTY() UImage Preview;
    UPROPERTY() UButton PreviewDrag;
    UPROPERTY() UCanvasPanelSlot ImageSlot;
    UPROPERTY() UCanvasPanelSlot PreviewDragSlot;
    UPROPERTY() UCanvasPanelSlot ToolbarSlot;
    UPROPERTY() UTextBlock MaleLabel;
    UPROPERTY() UTextBlock ZoomLabel;
    UPROPERTY() UTextBlock BrightnessLabel;
    UPROPERTY() UTextBlock FillLightLabel;
    UPROPERTY() APlayerController EditingController;

    bool Editing = false;
    bool CursorWasVisible = false;
    bool Dragging = false;
    FVector2D DragOffset;
    bool MiddleWasDown = false;
    bool OrbitDragging = false;
    FVector2D LastOrbitMouse;

    bool Build(USecondCameraOverlayState State)
    {
        Canvas = Cast<UCanvasPanel>(ConstructWidget(UCanvasPanel));
        Preview = Cast<UImage>(ConstructWidget(UImage));
        PreviewDrag = Cast<UButton>(ConstructWidget(UButton));
        Toolbar = Cast<UCanvasPanel>(ConstructWidget(UCanvasPanel));
        if (!IsValid(Canvas) || !IsValid(Preview) || !IsValid(PreviewDrag) || !IsValid(Toolbar))
            return false;

        SetRootWidget(Canvas);
        SetVisibility(ESlateVisibility::SelfHitTestInvisible);
        Canvas.SetVisibility(ESlateVisibility::SelfHitTestInvisible);
        Preview.SetVisibility(ESlateVisibility::Hidden);
        SetPreviewTarget(State.RenderTarget);
        PreviewDrag.SetRenderOpacity(0.0f);
        PreviewDrag.SetVisibility(ESlateVisibility::Collapsed);
        ImageSlot = Canvas.AddChildToCanvas(Preview);
        PreviewDragSlot = Canvas.AddChildToCanvas(PreviewDrag);
        ToolbarSlot = Canvas.AddChildToCanvas(Toolbar);
        if (!IsValid(ImageSlot) || !IsValid(PreviewDragSlot) || !IsValid(ToolbarSlot))
            return false;

        PreviewDragSlot.SetZOrder(1);
        ToolbarSlot.SetSize(FVector2D(198.0, 112.0));
        ToolbarSlot.SetZOrder(2);
        Toolbar.SetVisibility(ESlateVisibility::Collapsed);

        UTextBlock Label;
        UButton Drag = AddControl(DHLocale::GetText("SecondCamera.Drag"), 0.0, 40.0, Label);
        UButton Smaller = AddControl("-", 42.0, 22.0, Label);
        UButton Larger = AddControl("+", 66.0, 22.0, Label);
        UButton Male = AddControl(DHLocale::GetText("SecondCamera.MaleOff"), 90.0, 64.0, MaleLabel);
        UButton Done = AddControl(DHLocale::GetText("SecondCamera.Done"), 156.0, 42.0, Label);
        if (!IsValid(Drag) || !IsValid(Smaller) || !IsValid(Larger) || !IsValid(Male) || !IsValid(Done))
            return false;

        Drag.OnPressed.AddUFunction(this, n"BeginDrag");
        Drag.OnReleased.AddUFunction(this, n"EndDrag");
        PreviewDrag.OnPressed.AddUFunction(this, n"BeginDrag");
        PreviewDrag.OnReleased.AddUFunction(this, n"EndDrag");
        Smaller.OnClicked.AddUFunction(this, n"ShrinkWindow");
        Larger.OnClicked.AddUFunction(this, n"GrowWindow");
        Male.OnClicked.AddUFunction(this, n"ToggleMale");
        Done.OnClicked.AddUFunction(this, n"EndEditing");
        UpdateMaleLabel(State.ShowMaleNPCs);
        return BuildZoomSlider(State.CameraZoom) && BuildOrbitControls()
            && BuildFillLightSlider(State.FillLightStrength);
    }

    bool BuildOrbitControls()
    {
        UTextBlock ResetLabel;
        UButton Reset = AddControl(DHLocale::GetText("SecondCamera.ResetOrbit"), 134.0, 64.0, ResetLabel, 56.0);
        UTextBlock Hint = CreateToolbarLabel(DHLocale::GetText("SecondCamera.OrbitHint"));
        if (!IsValid(Hint) || !IsValid(Reset))
            return false;

        UCanvasPanelSlot HintSlot = Toolbar.AddChildToCanvas(Hint);
        if (!IsValid(HintSlot))
            return false;

        HintSlot.SetPosition(FVector2D(4.0, 62.0));
        HintSlot.SetSize(FVector2D(128.0, 20.0));
        Reset.OnClicked.AddUFunction(this, n"ResetOrbit");
        return true;
    }

    UFUNCTION()
    void ResetOrbit()
    {
        USecondCameraOverlayState State = USecondCameraOverlayState::Get();
        if (IsValid(State))
            State.ManualOrbit = false;
    }

    bool BuildZoomSlider(float32 Zoom)
    {
        USlider Slider = AddSliderRow(28.0, ZoomLabel);
        if (!IsValid(Slider))
            return false;

        Slider.SetMinValue(0.80f);
        Slider.SetMaxValue(3.50f);
        Slider.SetValue(Zoom);
        UpdateSliderLabel(ZoomLabel, "SecondCamera.Zoom", Zoom);
        Slider.OnValueChanged.AddUFunction(this, n"ChangeCameraZoom");
        return true;
    }

/*
    bool BuildBrightnessSlider(float32 Brightness)
    {
        USlider Slider = AddSliderRow(84.0, BrightnessLabel);
        if (!IsValid(Slider))
            return false;

        Slider.SetMinValue(0.80f);
        Slider.SetMaxValue(1.30f);
        Slider.SetValue(Brightness);
        UpdateSliderLabel(BrightnessLabel, "SecondCamera.Brightness", Brightness);
        Slider.OnValueChanged.AddUFunction(this, n"ChangeBrightness");
        return true;
    }
*/

    bool BuildFillLightSlider(float32 Strength)
    {
        USlider Slider = AddSliderRow(84.0, FillLightLabel);
        if (!IsValid(Slider))
            return false;

        Slider.SetMinValue(0.0f);
        Slider.SetMaxValue(2.00f);
        Slider.SetValue(Strength);
        UpdateSliderLabel(FillLightLabel, "SecondCamera.FillLight", Strength);
        Slider.OnValueChanged.AddUFunction(this, n"ChangeFillLight");
        return true;
    }

    USlider AddSliderRow(double Top, UTextBlock&out Label)
    {
        Label = CreateToolbarLabel("");
        USlider Slider = Cast<USlider>(ConstructWidget(USlider));
        if (!IsValid(Label) || !IsValid(Slider))
            return nullptr;

        UCanvasPanelSlot LabelSlot = Toolbar.AddChildToCanvas(Label);
        UCanvasPanelSlot SliderSlot = Toolbar.AddChildToCanvas(Slider);
        if (!IsValid(LabelSlot) || !IsValid(SliderSlot))
            return nullptr;

        LabelSlot.SetPosition(FVector2D(4.0, Top + 6.0));
        LabelSlot.SetSize(FVector2D(86.0, 20.0));
        SliderSlot.SetPosition(FVector2D(94.0, Top));
        SliderSlot.SetSize(FVector2D(100.0, 28.0));
        return Slider;
    }

    UFUNCTION()
    void ChangeCameraZoom(float32 Value)
    {
        USecondCameraOverlayState State = USecondCameraOverlayState::Get();
        if (!IsValid(State))
            return;

        State.CameraZoom = Value;
        UpdateSliderLabel(ZoomLabel, "SecondCamera.Zoom", Value);
    }

    UFUNCTION()
    void ChangeBrightness(float32 Value)
    {
        USecondCameraOverlayState State = USecondCameraOverlayState::Get();
        if (!IsValid(State))
            return;

        State.PreviewBrightness = Value;
        UpdateSliderLabel(BrightnessLabel, "SecondCamera.Brightness", Value);
    }

    UFUNCTION()
    void ChangeFillLight(float32 Value)
    {
        USecondCameraOverlayState State = USecondCameraOverlayState::Get();
        if (!IsValid(State))
            return;

        State.FillLightStrength = Value;
        if (IsValid(State.CaptureActor) && IsValid(State.CaptureActor.CaptureFillLight))
            State.CaptureActor.CaptureFillLight.SetIntensity(State.GetFillLightIntensity());
        UpdateSliderLabel(FillLightLabel, "SecondCamera.FillLight", Value);
    }

    void UpdateSliderLabel(UTextBlock Label, const FString&in CaptionKey, float32 Value)
    {
        FString Caption = DHLocale::GetText(CaptionKey);
        int Percent = int(Value * 100.0f + 0.5f);
        Label.SetText(FText::FromString(f"{Caption} {Percent}%"));
    }

    UButton AddControl(const FString&in Caption, double Left, double Width, UTextBlock&out Label, double Top = 0.0)
    {
        UButton Button = Cast<UButton>(ConstructWidget(UButton));
        Label = CreateToolbarLabel(Caption);
        if (!IsValid(Button) || !IsValid(Label))
            return nullptr;

        Button.SetContent(Label);

        UCanvasPanelSlot ControlSlot = Toolbar.AddChildToCanvas(Button);
        if (!IsValid(ControlSlot))
            return nullptr;
        ControlSlot.SetPosition(FVector2D(Left, Top));
        ControlSlot.SetSize(FVector2D(Width, 28.0));
        return Button;
    }

    UTextBlock CreateToolbarLabel(const FString&in Caption)
    {
        UTextBlock Label = Cast<UTextBlock>(ConstructWidget(UTextBlock));
        if (!IsValid(Label))
            return nullptr;

        FSlateFontInfo Font = Label.GetFont();
        Font.Size = 10.0f;
        Label.SetFont(Font);
        Label.SetText(FText::FromString(Caption));
        Label.SetVisibility(ESlateVisibility::HitTestInvisible);
        return Label;
    }

    void SetPreviewTarget(UTextureRenderTarget2D Target)
    {
        Preview.SetBrushResourceObject(Target);
    }

    void SetPreviewVisible(bool Visible)
    {
        ESlateVisibility PreviewVisibility = Visible ? ESlateVisibility::HitTestInvisible : ESlateVisibility::Hidden;
        if (Preview.GetVisibility() != PreviewVisibility)
        {
            Preview.SetVisibility(PreviewVisibility);
            UpdatePreviewDragVisibility();
        }
    }

    void UpdatePreviewDragVisibility()
    {
        bool CanDrag = Editing && Preview.GetVisibility() == ESlateVisibility::HitTestInvisible;
        PreviewDrag.SetVisibility(CanDrag ? ESlateVisibility::Visible : ESlateVisibility::Collapsed);
    }

    void ToggleEditing(APlayerController PC)
    {
        if (Editing)
        {
            EndEditing();
            return;
        }
        if (!IsValid(PC))
            return;

        Editing = true;
        EditingController = PC;
        MiddleWasDown = DHInput::IsDown(DHInput::GetKey("MiddleMouseButton"));
        CursorWasVisible = PC.GetbShowMouseCursor();
        PC.SetIgnoreLookInput(true);
        PC.SetbShowMouseCursor(true);
        Widget::SetInputMode_GameAndUIEx(PC, nullptr, EMouseLockMode::DoNotLock, false, false);
        Toolbar.SetVisibility(ESlateVisibility::SelfHitTestInvisible);
        UpdatePreviewDragVisibility();
    }

    UFUNCTION()
    void EndEditing()
    {
        if (!Editing)
            return;

        Editing = false;
        Dragging = false;
        OrbitDragging = false;
        Toolbar.SetVisibility(ESlateVisibility::Collapsed);
        UpdatePreviewDragVisibility();
        if (IsValid(EditingController))
        {
            EditingController.SetIgnoreLookInput(false);
            GlobalFunctionLibrary::ResetInputModel(EditingController);
            EditingController.SetbShowMouseCursor(CursorWasVisible);
        }
        EditingController = nullptr;
    }

    UFUNCTION()
    void BeginDrag()
    {
        if (!Editing || OrbitDragging)
            return;

        DragOffset = WidgetLayout::GetMousePositionOnViewport() - ImageSlot.GetPosition();
        Dragging = true;
    }

    UFUNCTION()
    void EndDrag()
    {
        if (!Dragging)
            return;

        USecondCameraOverlayState State = USecondCameraOverlayState::Get();
        if (IsValid(State))
            UpdateLayout(State);
        Dragging = false;
    }

    FVector2D ReadOrbitInput(float32 DeltaTime)
    {
        if (!Editing || !IsValid(EditingController))
            return FVector2D(0.0, 0.0);

        bool MiddleDown = DHInput::IsDown(DHInput::GetKey("MiddleMouseButton"));
        bool MiddlePressed = MiddleDown && !MiddleWasDown;
        MiddleWasDown = MiddleDown;
        float32 MouseX = 0.0f;
        float32 MouseY = 0.0f;
        if (MiddleDown && !Dragging && Preview.GetVisibility() == ESlateVisibility::HitTestInvisible
            && EditingController.GetMousePosition(MouseX, MouseY))
        {
            double Dpi = ViewportDpi();
            FVector2D Mouse(MouseX / Dpi, MouseY / Dpi);
            if (OrbitDragging)
            {
                FVector2D Delta = Mouse - LastOrbitMouse;
                LastOrbitMouse = Mouse;
                return FVector2D(Delta.X * 0.35, -Delta.Y * 0.35);
            }

            FVector2D Relative = Mouse - ImageSlot.GetPosition();
            FVector2D Size = ImageSlot.GetSize();
            OrbitDragging = MiddlePressed && Relative.X >= 0.0 && Relative.X < Size.X
                && Relative.Y >= 0.0 && Relative.Y < Size.Y;
            if (OrbitDragging)
                LastOrbitMouse = Mouse;
        }
        else
            OrbitDragging = false;

        if (!DHInput::IsDown(DHInput::GetKey("LeftAlt")) && !DHInput::IsDown(DHInput::GetKey("RightAlt")))
            return FVector2D(0.0, 0.0);

        double Horizontal = (DHInput::IsDown(DHInput::GetKey("Right")) ? 1.0 : 0.0)
                          - (DHInput::IsDown(DHInput::GetKey("Left")) ? 1.0 : 0.0);
        double Vertical = (DHInput::IsDown(DHInput::GetKey("Up")) ? 1.0 : 0.0)
                        - (DHInput::IsDown(DHInput::GetKey("Down")) ? 1.0 : 0.0);
        double Step = AS_Math::FMin(double(DeltaTime), 0.05) * 90.0;
        return FVector2D(Horizontal * Step, Vertical * Step);
    }

    double ViewportDpi()
    {
        return AS_Math::FMax(0.25, WidgetLayout::GetViewportScale());
    }

    void UpdateLayout(USecondCameraOverlayState State)
    {
        FVector2D Pixels = WidgetLayout::GetViewportSize();
        if (Pixels.X <= 0.0 || Pixels.Y <= 0.0)
            return;

        double Dpi = ViewportDpi();
        FVector2D View = FVector2D(Pixels.X / Dpi, Pixels.Y / Dpi);
        FVector2D ToolbarSize = ToolbarSlot.GetSize();
        const double ToolbarGap = 6.0;
        double ToolbarSpace = Editing ? ToolbarGap + ToolbarSize.Y : 0.0;
        double PreviewHeight = AS_Math::FMax(0.0, View.Y - ToolbarSpace);
        double Scale = AS_Math::FMin(State.WindowScale, AS_Math::FMin(View.X / 200.0, PreviewHeight / 400.0));
        FVector2D Size = FVector2D(200.0 * Scale, 400.0 * Scale);
        double Width = Editing ? AS_Math::FMax(Size.X, ToolbarSize.X) : Size.X;
        double Height = Size.Y + ToolbarSpace;
        FVector2D DesiredPosition = Dragging
            ? WidgetLayout::GetMousePositionOnViewport() - DragOffset
            : State.WindowPosition;
        FVector2D Position = FVector2D(
            AS_Math::FClamp(DesiredPosition.X, 0.0, AS_Math::FMax(0.0, View.X - Width)),
            AS_Math::FClamp(DesiredPosition.Y, -Size.Y * 0.5, AS_Math::FMax(0.0, View.Y - Height)));
        if (Dragging)
            State.WindowPosition = Position;

        if (ImageSlot.GetSize() != Size)
        {
            ImageSlot.SetSize(Size);
            PreviewDragSlot.SetSize(Size);
        }
        if (ImageSlot.GetPosition() != Position)
        {
            ImageSlot.SetPosition(Position);
            PreviewDragSlot.SetPosition(Position);
        }

        if (Editing)
        {
            FVector2D ToolbarPosition(Position.X, Position.Y + Size.Y + ToolbarGap);
            if (ToolbarSlot.GetPosition() != ToolbarPosition)
                ToolbarSlot.SetPosition(ToolbarPosition);
        }
    }

    UFUNCTION()
    void ShrinkWindow()
    {
        ChangeWindowScale(-0.15);
    }

    UFUNCTION()
    void GrowWindow()
    {
        ChangeWindowScale(0.15);
    }

    void ChangeWindowScale(double Step)
    {
        USecondCameraOverlayState State = USecondCameraOverlayState::Get();
        if (IsValid(State))
        {
            State.WindowScale = AS_Math::FClamp(State.WindowScale + Step, 0.60, 1.80);
            UpdateLayout(State);
        }
    }

    UFUNCTION()
    void ToggleMale()
    {
        USecondCameraOverlayState State = USecondCameraOverlayState::Get();
        if (IsValid(State))
        {
            State.ShowMaleNPCs = !State.ShowMaleNPCs;
            State.CaptureListDirty = true;
            UpdateMaleLabel(State.ShowMaleNPCs);
        }
    }

    void UpdateMaleLabel(bool ShowMale)
    {
        MaleLabel.SetText(FText::FromString(DHLocale::GetText(ShowMale ? "SecondCamera.MaleOn" : "SecondCamera.MaleOff")));
    }
}
