class ASecondCameraOverlayCapture : AActor
{
    UPROPERTY(DefaultComponent, RootComponent)
    USceneComponent CaptureRoot;

    UPROPERTY(DefaultComponent, Attach = CaptureRoot)
    USceneCaptureComponent2D CharacterCapture;

    UPROPERTY(DefaultComponent, Attach = CaptureRoot)
    USceneCaptureComponent2D OpacityCapture;

    UPROPERTY(DefaultComponent, Attach = CaptureRoot)
    UPointLightComponent CaptureFillLight;

    default CharacterCapture.bCaptureEveryFrame = false;
    default CharacterCapture.bCaptureOnMovement = false;
    default CharacterCapture.bAlwaysPersistRenderingState = true;
    default CharacterCapture.CaptureSource = ESceneCaptureSource::SCS_FinalColorLDR;
    default CharacterCapture.PrimitiveRenderMode = ESceneCapturePrimitiveRenderMode::PRM_UseShowOnlyList;
    default CharacterCapture.FOVAngle = 35.0;

    default OpacityCapture.bCaptureEveryFrame = false;
    default OpacityCapture.bCaptureOnMovement = false;
    default OpacityCapture.CaptureSource = ESceneCaptureSource::SCS_SceneColorHDR;
    default OpacityCapture.PrimitiveRenderMode = ESceneCapturePrimitiveRenderMode::PRM_UseShowOnlyList;
    default OpacityCapture.FOVAngle = 35.0;

}

class USecondCameraOverlayState : UScriptGameInstanceSubsystem
{
    bool RequestedVisible = true;
    bool SetupFailed = false;
    FVector2D WindowPosition = FVector2D(105.0, 42.0);
    double WindowScale = 1.0;
    float32 CameraZoom = 1.25f;
    float32 PreviewBrightness = 1.00f;
    float32 FillLightStrength = 1.0f;
    bool ManualOrbit = false;
    FRotator OrbitAngles;
    bool ShowMaleNPCs = false;
    bool CaptureListDirty = false;
    float32 CaptureListDelay = 0.0f;
    AActor Target;
    FString TargetSource;
    float32 TargetCheckDelay = 0.0f;
    USkeletalMeshComponent FollowMesh;
    FName HeadBone;
    FName PelvisBone;
    FName LeftShoulder;
    FName RightShoulder;
    bool HasShoulders = false;
    bool HasMouthSocket = false;
    FString FacingSource;
    ASecondCameraOverlayCapture CaptureActor;
    UTextureRenderTarget2D RenderTarget;
    UTextureRenderTarget2D ColorTarget;
    UTextureRenderTarget2D OpacityTarget;
    USecondCameraOverlayWidget Panel;

    float32 GetFillLightIntensity()
    {
        return FillLightStrength * 4500.0f;
    }
}

class USecondCameraOverlayInput : UScriptWorldSubsystem
{
    bool LoadedKey = false;
    FKey ToggleKey;
    FKey EditKey;
    int RenderWidth = 640;

    UFUNCTION(BlueprintOverride)
    void Tick(float32 DeltaTime)
    {
        USecondCameraOverlayState State = USecondCameraOverlayState::Get();
        if (!IsValid(State))
            return;

        if (!LoadedKey)
        {
            DHConfigValues Settings = DHConfig::Get();
            ToggleKey = Settings.GetHotkey("ToggleCamera");
            EditKey = Settings.GetHotkey("EditOverlay");
            FString Resolution = Settings.GetSelection("RenderResolution");
            if (Resolution == "320x640")
                RenderWidth = 320;
            else if (Resolution == "960x1920")
                RenderWidth = 960;
            else if (Resolution == "1280x2560")
                RenderWidth = 1280;
            State.ShowMaleNPCs = Settings.GetBoolean("ShowMaleNPCs");
            State.CaptureListDirty = true;
            LoadedKey = true;
            DHUtil::PrintOnce("SecondCameraOverlay.Load", "Second Camera overlay ready");
        }

        if (ToggleKey.IsValid() && DHInput::WasPressed(ToggleKey))
        {
            State.RequestedVisible = !State.RequestedVisible;
            if (!State.RequestedVisible)
                RemoveOverlay(State);
            else
                State.SetupFailed = false;
            DHUtil::ShowToast(State.RequestedVisible
                ? DHLocale::GetText("SecondCamera.On")
                : DHLocale::GetText("SecondCamera.Off"), 2.5);
        }

        if (State.RequestedVisible)
        {
            if ((!IsValid(State.CaptureActor) || !IsValid(State.Panel)) && !State.SetupFailed)
                CreateOverlay(State);
            if (IsValid(State.CaptureActor) && IsValid(State.Panel))
            {
                if (EditKey.IsValid() && DHInput::WasPressed(EditKey))
                    State.Panel.ToggleEditing(Gameplay::GetPlayerController(0));
                State.Panel.UpdateLayout(State);
                FVector2D OrbitDelta = State.Panel.ReadOrbitInput(DeltaTime);
                UpdateCapture(State, DeltaTime, OrbitDelta);
            }
        }
    }

    void CreateOverlay(USecondCameraOverlayState State)
    {
        RemoveOverlay(State);
        APlayerController PC = Gameplay::GetPlayerController(0);
        if (!IsValid(PC))
            return;

        if (!CreateCapture(State))
        {
            DHUtil::Print("Second Camera: capture creation failed");
            State.SetupFailed = true;
            return;
        }

        State.Panel = Cast<USecondCameraOverlayWidget>(WidgetBlueprint::CreateWidget(USecondCameraOverlayWidget, PC));
        if (!IsValid(State.Panel) || !State.Panel.Build(State))
        {
            DHUtil::Print("Second Camera: overlay widget creation failed");
            RemoveOverlay(State);
            State.SetupFailed = true;
            return;
        }

        State.Panel.AddToViewport(100);
        State.Panel.UpdateLayout(State);
        const int RenderHeight = RenderWidth * 2;
        const float32 LightIntensity = State.GetFillLightIntensity();
        DHUtil::Print(f"Second Camera 1.4.5 overlay created targetSize={RenderWidth}x{RenderHeight} background=transparent captureLight={LightIntensity}");
    }

    bool CreateCapture(USecondCameraOverlayState State)
    {
        const int RenderHeight = RenderWidth * 2;
        UTextureRenderTarget2D RenderTarget = CreateTarget(RenderHeight, 0.0f);
        UTextureRenderTarget2D ColorTarget = CreateTarget(RenderHeight, 0.0f);
        UTextureRenderTarget2D OpacityTarget = CreateTarget(RenderHeight, 1.0f);
        if (!IsValid(RenderTarget) || !IsValid(ColorTarget) || !IsValid(OpacityTarget))
            return false;

        ASecondCameraOverlayCapture Capture = Cast<ASecondCameraOverlayCapture>(SpawnActor(ASecondCameraOverlayCapture, FVector(), FRotator()));
        if (!IsValid(Capture))
            return false;
        if (!IsValid(Capture.CharacterCapture) || !IsValid(Capture.OpacityCapture) || !IsValid(Capture.CaptureFillLight))
        {
            Capture.DestroyActor();
            return false;
        }
        Capture.CharacterCapture.TextureTarget = ColorTarget;
        Capture.OpacityCapture.TextureTarget = OpacityTarget;

        // Keep the light attached to CaptureRoot. It is enabled only during the two captures.
        UPointLightComponent Light = Capture.CaptureFillLight;
        Light.SetMobility(EComponentMobility::Movable);
        Light.SetVisibility(false);
        Light.SetIntensity(State.GetFillLightIntensity());
        Light.SetAttenuationRadius(900.0f);
        Light.SetUseInverseSquaredFalloff(true);
        Light.SetLightFalloffExponent(2.0f);
        Light.SetCastShadows(false);

        TArray<FEngineShowFlagsSetting> Flags;
        DisableCaptureFlag(Flags, "Atmosphere");
        DisableCaptureFlag(Flags, "Cloud");
        DisableCaptureFlag(Flags, "Fog");
        DisableCaptureFlag(Flags, "VolumetricFog");
        DisableCaptureFlag(Flags, "DynamicShadows");
        DisableCaptureFlag(Flags, "AmbientOcclusion");
        DisableCaptureFlag(Flags, "ScreenSpaceReflections");
        Capture.OpacityCapture.SetShowFlagSettings(Flags);

        if (IsValid(State.CaptureActor))
            State.CaptureActor.DestroyActor();
        State.CaptureActor = Capture;
        State.RenderTarget = RenderTarget;
        State.ColorTarget = ColorTarget;
        State.OpacityTarget = OpacityTarget;
        return true;
    }

    UTextureRenderTarget2D CreateTarget(int Height, float32 ClearAlpha)
    {
        return Rendering::CreateRenderTarget2D(RenderWidth, Height, ETextureRenderTargetFormat::RTF_RGBA8,
                                               FLinearColor(0.0f, 0.0f, 0.0f, ClearAlpha));
    }

    void DisableCaptureFlag(TArray<FEngineShowFlagsSetting>&inout Flags, const FString&in FlagName)
    {
        FEngineShowFlagsSetting Flag;
        Flag.ShowFlagName = FlagName;
        Flag.Enabled = false;
        Flags.Add(Flag);
    }

    void UpdateCapture(USecondCameraOverlayState State, float32 DeltaTime, const FVector2D&in OrbitDelta)
    {
        State.TargetCheckDelay -= DeltaTime;
        State.CaptureListDelay -= DeltaTime;
        if (State.TargetCheckDelay <= 0.0f)
        {
            State.TargetCheckDelay = 0.25f;
            FString Source;
            USkeletalMeshComponent Body;
            AActor Target = FindTarget(Gameplay::GetPlayerController(0), Source, Body);
            bool TargetChanged = State.Target != Target || State.FollowMesh != Body || State.TargetSource != Source;
            if (TargetChanged)
            {
                if (IsValid(Target))
                {
                    if (CreateCapture(State))
                        State.Panel.SetPreviewTarget(State.RenderTarget);
                    else
                        DHUtil::Print("Second Camera: capture refresh failed; continuing with the existing capture");
                }
                SetTarget(State, Target, Body, Source);
            }
        }
        if (!IsValid(State.Target) || !IsValid(State.FollowMesh))
        {
            State.Panel.SetPreviewVisible(false);
            return;
        }

        if (State.CaptureListDirty || State.CaptureListDelay <= 0.0f)
            UpdateCaptureList(State, State.Target);
        FollowTarget(State, OrbitDelta);
        // Toggle visibility around the capture so the fill light does not remain in the main view.
        bool UseFillLight = State.FillLightStrength > 0.0f;
        if (UseFillLight)
            State.CaptureActor.CaptureFillLight.SetVisibility(true);
        State.CaptureActor.CharacterCapture.CaptureScene();
        State.CaptureActor.OpacityCapture.CaptureScene();
        bool Composited = CompositeCapture(State);
        if (UseFillLight)
            State.CaptureActor.CaptureFillLight.SetVisibility(false);
        State.Panel.SetPreviewVisible(Composited);
    }

    bool CompositeCapture(USecondCameraOverlayState State)
    {
        Rendering::ClearRenderTarget2D(State.RenderTarget, FLinearColor(0.0f, 0.0f, 0.0f, 1.0f));
        UCanvas DrawCanvas;
        FVector2D Size;
        FDrawToRenderTargetContext Context;
        Rendering::BeginDrawCanvasToRenderTarget(State.RenderTarget, DrawCanvas, Size, Context);
        if (!IsValid(DrawCanvas))
            return false;

        const FVector2D Origin(0.0, 0.0);
        const FVector2D UVSize(1.0, 1.0);
        const FVector2D Pivot(0.5, 0.5);
        const FLinearColor MaskTint(1.0f, 1.0f, 1.0f, 1.0f);
        // HDR capture gives inverse opacity. Holdout multiplies destination alpha by one minus that value.
        DrawCanvas.DrawTexture(State.OpacityTarget, Origin, Size, Origin, UVSize, MaskTint, EBlendMode::BLEND_AlphaHoldout, 0.0f, Pivot);

        // Additive draws preserve alpha. Split gains above one so each draw uses a tint within the vertex color range.
        float32 Brightness = State.PreviewBrightness;
        float32 BaseGain = Brightness > 1.0f ? 1.0f : Brightness;
        FLinearColor ColorTint(BaseGain, BaseGain, BaseGain, 1.0f);
        DrawCanvas.DrawTexture(State.ColorTarget, Origin, Size, Origin, UVSize, ColorTint, EBlendMode::BLEND_Additive, 0.0f, Pivot);
        if (Brightness > 1.0f)
        {
            float32 ExtraGain = Brightness - 1.0f;
            FLinearColor ExtraTint(ExtraGain, ExtraGain, ExtraGain, 1.0f);
            DrawCanvas.DrawTexture(State.ColorTarget, Origin, Size, Origin, UVSize, ExtraTint, EBlendMode::BLEND_Additive, 0.0f, Pivot);
        }
        Rendering::EndDrawCanvasToRenderTarget(Context);
        return true;
    }

    void FollowTarget(USecondCameraOverlayState State, const FVector2D&in OrbitDelta)
    {
        AActor Target = State.Target;
        FVector Focus = Target.GetActorLocation() + FVector(0.0, 0.0, 100.0);
        FVector Up(0.0, 0.0, 1.0);
        FVector Front = Target.GetActorRightVector();
        FString FacingSource = "actor-right";
        if (IsValid(State.FollowMesh))
        {
            USkeletalMeshComponent Mesh = State.FollowMesh;
            FVector Pelvis = Mesh.GetSocketLocation(State.PelvisBone);
            FVector HeadFromPelvis = Mesh.GetSocketLocation(State.HeadBone) - Pelvis;
            if (HeadFromPelvis.SizeSquared() > 25.0)
            {
                Focus = Pelvis + HeadFromPelvis * 0.33;
                Up = HeadFromPelvis.GetSafeNormal();
                FVector ModelFront;
                if (State.HasShoulders)
                {
                    FVector Right = Mesh.GetSocketLocation(State.RightShoulder) - Mesh.GetSocketLocation(State.LeftShoulder);
                    ModelFront = FVector(Right.Y * Up.Z - Right.Z * Up.Y,
                                         Right.Z * Up.X - Right.X * Up.Z,
                                         Right.X * Up.Y - Right.Y * Up.X);
                    if (ModelFront.SizeSquared() > 1.0)
                        FacingSource = "shoulders";
                }
                if (FacingSource == "actor-right" && State.HasMouthSocket)
                {
                    FVector MouthFromHead = Mesh.GetSocketLocation(n"MouthSocket") - Mesh.GetSocketLocation(State.HeadBone);
                    double Height = MouthFromHead.X * Up.X + MouthFromHead.Y * Up.Y + MouthFromHead.Z * Up.Z;
                    ModelFront = MouthFromHead - Up * Height;
                    if (ModelFront.SizeSquared() > 1.0)
                        FacingSource = "mouth";
                }
                if (FacingSource != "actor-right")
                    Front = ModelFront.GetSafeNormal();
            }
        }

        if (State.FacingSource != FacingSource)
        {
            State.FacingSource = FacingSource;
            FString MeshName = IsValid(State.FollowMesh) ? State.FollowMesh.GetName().ToString() : "none";
            DHUtil::Print(f"Second Camera framing target={Target.GetName().ToString()} mesh={MeshName} facing={FacingSource}");
        }

        FVector CameraOffset = (Front * 360.0 + Up * 20.0) / State.CameraZoom;
        if (OrbitDelta.X != 0.0 || OrbitDelta.Y != 0.0)
        {
            if (!State.ManualOrbit)
            {
                State.OrbitAngles = CameraOffset.Rotation();
                State.ManualOrbit = true;
                DHUtil::Print("Second Camera manual orbit enabled");
            }

            State.OrbitAngles.Yaw = Math::UnwindDegrees(State.OrbitAngles.Yaw + OrbitDelta.X);
            State.OrbitAngles.Pitch = AS_Math::FClamp(State.OrbitAngles.Pitch + OrbitDelta.Y, -88.0, 88.0);
        }

        // World-space angles stay steady through pose changes while Focus follows the torso.
        if (State.ManualOrbit)
        {
            const float32 Yaw = float32(State.OrbitAngles.Yaw * 0.0174532925199433);
            const float32 Pitch = float32(State.OrbitAngles.Pitch * 0.0174532925199433);
            const double Horizontal = Math::Cos(Pitch);
            const double Radius = CameraOffset.Size();
            CameraOffset = FVector(Horizontal * Math::Cos(Yaw), Horizontal * Math::Sin(Yaw), Math::Sin(Pitch)) * Radius;
        }

        FVector CameraLocation = Focus + CameraOffset;
        State.CaptureActor.SetActorLocation(CameraLocation);
        State.CaptureActor.SetActorRotation((Focus - CameraLocation).Rotation());
    }

    bool IsVisibleBody(USkeletalMeshComponent Mesh)
    {
        return IsValid(Mesh) && Mesh.bVisible && !Mesh.bHiddenInGame && IsValid(Mesh.GetSkinnedAsset())
            && (Mesh.GetBoneIndex(n"M_Head") >= 0 || Mesh.GetBoneIndex(n"head") >= 0)
            && (Mesh.GetBoneIndex(n"M_Hips") >= 0 || Mesh.GetBoneIndex(n"pelvis") >= 0);
    }

    USkeletalMeshComponent FindVisibleBody(AActor Character)
    {
        if (!IsValid(Character))
            return nullptr;

        A_CharacterFemale Female = Cast<A_CharacterFemale>(Character);
        if (IsValid(Female) && Female.BodyParts.Num() > 0 && IsVisibleBody(Female.BodyParts[0]))
            return Female.BodyParts[0];

        TArray<UActorComponent> Components = Character.GetComponentsByClass(USkeletalMeshComponent);
        for (UActorComponent Component : Components)
        {
            USkeletalMeshComponent Mesh = Cast<USkeletalMeshComponent>(Component);
            if (IsVisibleBody(Mesh))
                return Mesh;
        }
        return nullptr;
    }

    void SetBody(USecondCameraOverlayState State, USkeletalMeshComponent Mesh)
    {
        State.FollowMesh = Mesh;
        if (!IsValid(Mesh))
            return;

        State.HeadBone = Mesh.GetBoneIndex(n"M_Head") >= 0 ? n"M_Head" : n"head";
        State.PelvisBone = Mesh.GetBoneIndex(n"M_Hips") >= 0 ? n"M_Hips" : n"pelvis";
        State.HasShoulders = TryShoulders(State, Mesh, n"upperarm_l", n"upperarm_r")
            || TryShoulders(State, Mesh, n"L_UpperArm", n"R_UpperArm")
            || TryShoulders(State, Mesh, n"L_Shoulder", n"R_Shoulder")
            || TryShoulders(State, Mesh, n"L_Arm", n"R_Arm")
            || TryShoulders(State, Mesh, n"clavicle_l", n"clavicle_r")
            || TryShoulders(State, Mesh, n"L_Clavicle", n"R_Clavicle");
        State.HasMouthSocket = Mesh.DoesSocketExist(n"MouthSocket");
    }

    bool TryShoulders(USecondCameraOverlayState State, USkeletalMeshComponent Mesh, FName Left, FName Right)
    {
        if (Mesh.GetBoneIndex(Left) < 0 || Mesh.GetBoneIndex(Right) < 0)
            return false;

        State.LeftShoulder = Left;
        State.RightShoulder = Right;
        return true;
    }

    void SetTarget(USecondCameraOverlayState State, AActor Target, USkeletalMeshComponent Body, const FString&in Source)
    {
        State.Target = Target;
        State.TargetSource = Source;
        State.FacingSource = "";
        SetBody(State, Body);
        if (!IsValid(Target))
        {
            State.CaptureActor.CharacterCapture.ClearShowOnlyComponents();
            State.CaptureActor.OpacityCapture.ClearShowOnlyComponents();
            DHUtil::Print("Second Camera: waiting for a visible character");
            return;
        }

        int ShownMeshes = UpdateCaptureList(State, Target);
        FString TargetName = Target.GetName().ToString();
        FString MeshName = Body.GetName().ToString();
        DHUtil::Print(f"Second Camera target={TargetName} source={Source} mesh={MeshName} shownComponents={ShownMeshes}");
    }

    int UpdateCaptureList(USecondCameraOverlayState State, AActor Target)
    {
        ASecondCameraOverlayCapture Capture = State.CaptureActor;
        Capture.CharacterCapture.ClearShowOnlyComponents();
        Capture.OpacityCapture.ClearShowOnlyComponents();
        int ShownMeshes = AddShownComponents(Capture, Target);

        int MaleActors = 0;
        int MaleComponents = 0;
        if (State.ShowMaleNPCs)
        {
            TArray<A_BaseAnimCharacter> Characters;
            GetAllActorsOfClass(Characters);
            for (A_BaseAnimCharacter Character : Characters)
            {
                if (!IsValid(Character) || Character == Target ||
                    (Cast<A_CharacterMale>(Character) == nullptr && Cast<A_BaseMonsterCharacter>(Character) == nullptr))
                    continue;

                int Added = AddShownComponents(Capture, Character);
                if (Added > 0)
                    MaleActors++;
                MaleComponents += Added;
            }
        }

        if (State.CaptureListDirty)
        {
            bool ShowMale = State.ShowMaleNPCs;
            DHUtil::Print(f"Second Camera NPC visibility enabled={ShowMale} maleActors={MaleActors} maleComponents={MaleComponents}");
        }
        State.CaptureListDirty = false;
        State.CaptureListDelay = 0.75f;
        return ShownMeshes + MaleComponents;
    }

    int AddShownComponents(ASecondCameraOverlayCapture Capture, AActor Character)
    {
        TArray<UActorComponent> Components = Character.GetComponentsByClass(UPrimitiveComponent);
        int Count = 0;
        for (UActorComponent Component : Components)
        {
            UPrimitiveComponent Primitive = Cast<UPrimitiveComponent>(Component);
            if (IsValid(Primitive))
            {
                Capture.CharacterCapture.ShowOnlyComponent(Primitive);
                Capture.OpacityCapture.ShowOnlyComponent(Primitive);
                Count++;
            }
        }
        return Count;
    }

    AActor FindTarget(APlayerController PC, FString&out Source, USkeletalMeshComponent&out Body)
    {
        Source = "";
        Body = nullptr;
        if (!IsValid(PC))
            return nullptr;

        A_RoomManager Room = Cast<A_RoomManager>(PC);
        if (IsValid(Room))
        {
            A_HPerformer Performer;
            if (IsValid(Room.ClientHManager) && IsValid(Room.ClientHManager.hManager))
                Performer = Room.ClientHManager.hManager.MyHPerformer;
            if (!IsValid(Performer) || Performer.CardID <= 0)
                Performer = Room.HPerformer;

            if (IsValid(Performer) && Performer.CardID > 0)
            {
                A_CharacterFemale Female = Cast<A_CharacterFemale>(Performer.FemaleAnimInstance);
                Body = FindVisibleBody(Female);
                if (IsValid(Body))
                {
                    Source = "performer";
                    return Female;
                }

                for (A_BaseAnimCharacter Role : Performer.AnimInstanceList)
                {
                    Female = Cast<A_CharacterFemale>(Role);
                    Body = FindVisibleBody(Female);
                    if (IsValid(Body))
                    {
                        Source = "performer-role";
                        return Female;
                    }
                }
            }

            A_AvatarPawn Avatar = Cast<A_AvatarPawn>(Room.PlayerAvatar);
            if (!IsValid(Avatar))
                Avatar = Cast<A_AvatarPawn>(PC.GetControlledPawn());
            Body = FindVisibleBody(Avatar);
            if (IsValid(Body))
            {
                Source = "player-avatar";
                return Avatar;
            }
        }

        TArray<A_CharacterFemale> Females;
        GetAllActorsOfClass(Females);
        AActor Best;
        double BestDistance = 0.0;
        APlayerCameraManager Camera = Gameplay::GetPlayerCameraManager(0);
        FVector ViewLocation = IsValid(Camera) ? Camera.GetCameraLocation() : PC.GetActorLocation();
        for (A_CharacterFemale Female : Females)
        {
            if (!IsValid(Female))
                continue;
            double Distance = (Female.GetActorLocation() - ViewLocation).SizeSquared();
            if (IsValid(Best) && Distance >= BestDistance)
                continue;
            USkeletalMeshComponent Mesh = FindVisibleBody(Female);
            if (IsValid(Mesh))
            {
                Best = Female;
                BestDistance = Distance;
                Body = Mesh;
            }
        }
        if (IsValid(Best))
            Source = "visible-female";
        return Best;
    }

    void RemoveOverlay(USecondCameraOverlayState State)
    {
        if (IsValid(State.Panel))
        {
            State.Panel.EndEditing();
            State.Panel.RemoveFromParent();
        }
        if (IsValid(State.CaptureActor))
            State.CaptureActor.DestroyActor();
        State.Panel = nullptr;
        State.CaptureActor = nullptr;
        State.Target = nullptr;
        State.TargetSource = "";
        State.TargetCheckDelay = 0.0f;
        State.FollowMesh = nullptr;
        State.FacingSource = "";
        State.RenderTarget = nullptr;
        State.ColorTarget = nullptr;
        State.OpacityTarget = nullptr;
    }
}

