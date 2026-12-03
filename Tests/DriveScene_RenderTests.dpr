program DriveScene_RenderTests;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// AviUtl2 の画像受け取りを再現し、本番 AUF2 の登録と描画を検査する。

{$APPTYPE CONSOLE}
{$R+}{$Q+}

uses
  System.SysUtils, System.Math, System.Diagnostics, Winapi.Windows, Vcl.Imaging.pngimage,
  AviUtl2FilterTypes in '..\Source\Lib\AviUtl2FilterTypes.pas',
  DriveScene_Settings in '..\Source\Common\DriveScene_Settings.pas',
  DriveScene_Route in '..\Source\Common\DriveScene_Route.pas';

type
  TGetTable = function: PFILTER_PLUGIN_TABLE; cdecl;
  TInitialize = function(Version: Cardinal): Byte; cdecl;
  TRequired = function: Cardinal; cdecl;
  TUninitialize = procedure; cdecl;
  TPixels = array of TPIXEL_RGBA;
  TOptions = array[0..Ord(High(TDrivePreset)) + 1] of TFILTER_ITEM_SELECT_ITEM;
  POptions = ^TOptions;

var
  Table: PFILTER_PLUGIN_TABLE;
  Preset, Direction, TrafficSide: PFILTER_ITEM_SELECT;
  Tracks: array[TDriveTrack] of PFILTER_ITEM_TRACK;
  Background: PFILTER_ITEM_CHECK;
  Video: TFILTER_PROC_VIDEO;
  Scene: TSCENE_INFO;
  Obj: TOBJECT_INFO;
  Captured: TPixels;
  OutputCalls, InputCalls, OutputWidth, OutputHeight: Integer;
  ImageDirectory: string;

procedure Check(Condition: Boolean; const MessageText: string);
begin
  if not Condition then raise Exception.Create(MessageText);
end;

procedure GetImage(Buffer: PPIXEL_RGBA); cdecl;
begin
  Inc(InputCalls);
end;

procedure SetImage(Buffer: PPIXEL_RGBA; Width, Height: Integer); cdecl;
begin
  Inc(OutputCalls);
  OutputWidth := Width;
  OutputHeight := Height;
  SetLength(Captured, Width * Height);
  Move(Buffer^, Captured[0], Length(Captured) * SizeOf(TPIXEL_RGBA));
end;

function Same(const A, B: TPixels): Boolean;
begin
  Result := (Length(A) = Length(B)) and
    CompareMem(@A[0], @B[0], Length(A) * SizeOf(TPIXEL_RGBA));
end;

function Draw(Time: Double): TPixels;
var
  Calls: Integer;
begin
  Obj.Time := Time;
  Calls := OutputCalls;
  Check(Table^.Func_Proc_Video(@Video) = 1, 'Production render failed');
  Check(OutputCalls = Calls + 1, 'Unexpected output callback count');
  Result := Copy(Captured);
end;

procedure SavePNG(const Pixels: TPixels; const Name: string);
var
  PNG: TPngImage;
  X, Y, I: Integer;
  Row: PByte;
begin
  if ImageDirectory = '' then Exit;
  PNG := TPngImage.CreateBlank(COLOR_RGBALPHA, 8, OutputWidth, OutputHeight);
  try
    for Y := 0 to OutputHeight - 1 do
    begin
      Row := PNG.Scanline[Y];
      for X := 0 to OutputWidth - 1 do
      begin
        I := Y * OutputWidth + X;
        Row[X * 3] := Pixels[I].B;
        Row[X * 3 + 1] := Pixels[I].G;
        Row[X * 3 + 2] := Pixels[I].R;
        PNG.AlphaScanline[Y]^[X] := Pixels[I].A;
      end;
    end;
    PNG.SaveToFile(ImageDirectory + Name + '.png');
  finally
    PNG.Free;
  end;
end;

procedure CheckOptions(Item: PFILTER_ITEM_SELECT; const Name: string; const Names: array of PWideChar);
var
  I: Integer;
begin
  Check((string(Item^.ItemType) = 'select') and (string(Item^.Name) = Name) and
    (Item^.Value = 0) and (Item^.List <> nil), 'Invalid selector: ' + Name);
  for I := 0 to High(Names) do
    Check((string(POptions(Item^.List)^[I].Name) = string(Names[I])) and
      (POptions(Item^.List)^[I].Value = I), 'Invalid selector option: ' + Name);
  Check(POptions(Item^.List)^[Length(Names)].Name = nil, 'Selector is missing a terminator');
end;

procedure BindItems;
var
  Item: PPointer;
  Track: TDriveTrack;
begin
  Item := PPointer(Table^.Items);
  Preset := Item^;
  Inc(Item);
  Direction := Item^;
  Inc(Item);
  TrafficSide := Item^;
  Inc(Item);
  CheckOptions(Preset, '景観プリセット', DRIVE_PRESET_NAMES);
  CheckOptions(Direction, '移動方向', DRIVE_DIRECTION_NAMES);
  CheckOptions(TrafficSide, '通行区分', DRIVE_TRAFFIC_NAMES);
  for Track := Low(TDriveTrack) to High(TDriveTrack) do
  begin
    Tracks[Track] := Item^;
    with Tracks[Track]^ do
      Check((string(ItemType) = 'track') and (string(Name) = string(DRIVE_TRACKS[Track].Name)) and
        (Value = DRIVE_TRACKS[Track].DefaultValue) and (S = DRIVE_TRACKS[Track].MinValue) and
        (E = DRIVE_TRACKS[Track].MaxValue) and (Step = 1),
        'Invalid numeric track');
    Inc(Item);
  end;
  Background := Item^;
  Check((string(Background^.ItemType) = 'check') and
    (string(Background^.Name) = '背景あり') and (Background^.Value = 1), 'Invalid background control');
  Inc(Item);
  Check(Item^ = nil, 'Unexpected trailing control');
end;

procedure CheckPresets;
var
  A, B, Transparent, SideStart: TPixels;
  P: TPIXEL_RGBA;
  Current, Previous: TDrivePreset;
  Images: array[TDrivePreset] of TPixels;
  HasClear, HasOpaque: Boolean;
begin
  for Current := Low(TDrivePreset) to High(TDrivePreset) do
  begin
    Preset^.Value := Ord(Current);
    A := Draw(0);
    B := Draw(1.6);
    Check(not Same(A, B), 'Preset does not move: ' + string(DRIVE_PRESET_NAMES[Current]));
    for P in A do Check(P.A = 255, 'Default background must be opaque');
    for Previous := Low(TDrivePreset) to Current do
      if Previous <> Current then
        Check(not Same(A, Images[Previous]), 'Presets must look different');
    Images[Current] := A;
    Tracks[wtSeed]^.Value := 42;
    Check(not Same(A, Draw(0)), 'Seed does not change preset: ' + string(DRIVE_PRESET_NAMES[Current]));
    Tracks[wtSeed]^.Value := DRIVE_TRACKS[wtSeed].DefaultValue;
    SavePNG(A, Format('%.2d', [Ord(Current)]));
    SavePNG(B, Format('%.2d_motion', [Ord(Current)]));
    Background^.Value := 0;
    Transparent := Draw(0);
    HasClear := False;
    HasOpaque := False;
    for P in Transparent do
    begin
      HasClear := HasClear or (P.A = 0);
      HasOpaque := HasOpaque or (P.A = 255);
    end;
    Check(HasClear and HasOpaque, 'Missing transparent opening or opaque terrain');
    SavePNG(Transparent, Format('%.2d_transparent', [Ord(Current)]));
    Background^.Value := 1;
    for var Movement := wdFar to wdLeft do
    begin
      Direction^.Value := Ord(Movement);
      SideStart := Draw(0);
      Check(not Same(SideStart, Draw(0.75)), 'Preset did not move in the selected direction');
    end;
    Direction^.Value := Ord(wdNear);
  end;
  Preset^.Value := Ord(wpRoad);
  Writeln('PASS: ten presets, four directions, opaque and transparent output');
end;

procedure ResetTracks;
begin
  for var Track := Low(TDriveTrack) to High(TDriveTrack) do
    Tracks[Track]^.Value := DRIVE_TRACKS[Track].DefaultValue;
end;

procedure CheckRoute;
var
  A, B: TDriveRoute;
  LeftTurn, RightTurn, Rise, Drop, Straight: Boolean;
  X, Y, CenterX, CenterY: Double;
begin
  LeftTurn := False;
  RightTurn := False;
  Rise := False;
  Drop := False;
  Straight := False;
  for var Seed := 0 to 63 do
  begin
    A.Initialize(Seed, 40, 1);
    A.OffsetAt(32, X, Y);
    LeftTurn := LeftTurn or (A.Curvature < -0.001);
    RightTurn := RightTurn or (A.Curvature > 0.001);
    Straight := Straight or (Abs(A.Curvature) < 1E-10);
    Rise := Rise or (Y > 0.1);
    Drop := Drop or (Y < -0.1);
    A.OffsetAt(0, CenterX, CenterY);
    Check((Abs(CenterX) < 1E-10) and (Abs(CenterY) < 1E-10), 'Road must start at camera station');
    B.Initialize(Seed, 40 + DRIVE_ROUTE_PERIOD, 1);
    B.OffsetAt(32, CenterX, CenterY);
    Check((Abs(X - CenterX) < 1E-10) and (Abs(Y - CenterY) < 1E-10), 'Route wrap changed the road');
    A.Initialize(Seed, DRIVE_SECTION_LENGTH - 0.001, 1);
    B.Initialize(Seed, DRIVE_SECTION_LENGTH + 0.001, 1);
    A.OffsetAt(45.001, X, Y);
    B.OffsetAt(44.999, CenterX, CenterY);
    Check((Abs(X - CenterX) < 0.002) and (Abs(Y - CenterY) < 0.002),
      'Discontinuity at road section boundary');
  end;
  Check(LeftTurn and RightTurn and Straight and Rise and Drop, 'Missing seeded curve or grade types');
  Writeln('PASS: straight, left and right curves, rises and drops, continuity and wrapping');
end;

procedure CheckSpeedAndTraffic;
var
  A, B: TPixels;
begin
  Preset^.Value := Ord(wpTunnel);
  Tracks[wtVibration]^.Value := 0;
  Tracks[wtTraffic]^.Value := 0;
  Tracks[wtSpeed]^.Value := 0;
  A := Draw(0);
  Check(Same(A, Draw(12)), 'Stopped camera must stay at the start');
  Tracks[wtSpeed]^.Value := 40;
  Check(Same(A, Draw(0)), 'Moving camera starts on the same road station');
  Check(not Same(A, Draw(1)), 'Camera did not start moving at 40 km/h');
  A := Draw(7.2);
  Tracks[wtSpeed]^.Value := 20;
  Check(Same(A, Draw(14.4)), 'Road changed at equal travelled distance');
  A := Draw(7.2);
  Tracks[wtSpeed]^.Value := 45;
  B := Draw(3.2);
  Check(not Same(A, B), 'Curvature did not change roll at a higher speed');
  SavePNG(B, 'curve_roll');
  A := Draw(0);
  Tracks[wtSpeed]^.Value := 210;
  B := Draw(0);
  Check(not Same(A, B), 'High speed did not apply motion blur');
  SavePNG(B, 'speed_210');
  Tracks[wtSpeed]^.Value := 40;
  A := Draw(1.2);
  Tracks[wtVibration]^.Value := 100;
  B := Draw(1.2);
  Check(not Same(A, B), 'Vibration control did not affect the running camera');
  SavePNG(B, 'vibration_100');
  Tracks[wtSpeed]^.Value := 0;
  A := Draw(1.2);
  Check(Same(A, Draw(7)), 'Stopped camera still vibrates');

  Tracks[wtVibration]^.Value := 0;
  Tracks[wtTraffic]^.Value := 100;
  B := Draw(1.2);
  Check(not Same(A, B), 'Traffic amount did not add a vehicle');
  Check(not Same(B, Draw(1.8)), 'Oncoming vehicles must move while the camera is stopped');
  SavePNG(B, 'traffic_left_hand');
  TrafficSide^.Value := Ord(tsRight);
  A := Draw(1.2);
  Check(not Same(A, B), 'Traffic side did not move the lane');
  SavePNG(A, 'traffic_right_hand');
  Direction^.Value := Ord(wdFar);
  SavePNG(Draw(0.5), 'traffic_rear_view');
  Direction^.Value := Ord(wdNear);
  TrafficSide^.Value := Ord(tsLeft);
  Preset^.Value := Ord(wpRoad);
  ResetTracks;
  Writeln('PASS: km/h, stopped camera, distance, automatic exposure, vibration and traffic');
end;

procedure CheckCurveBank;
const
  STATION = 40.0;
  BANK_IMAGES: array[Boolean] of string = ('bank_left_90', 'bank_right_90');
var
  Route: TDriveRoute;
  Pixels: TPixels;
  Turn, Seed, RowStart, LeftX, RightX: Integer;
  Found: Boolean;

  function SkySlope: Integer;
  begin
    // 空のグラデーションは地平線に向かって明るくなる。左右の明度差から傾きの向きを調べる。
    Result := Integer(Pixels[RowStart + RightX].R) - Pixels[RowStart + LeftX].R;
  end;

begin
  Tracks[wtDensity]^.Value := 0;
  Tracks[wtTraffic]^.Value := 0;
  Tracks[wtVibration]^.Value := 0;
  RowStart := (Scene.Height div 5) * Scene.Width;
  LeftX := Scene.Width div 4;
  RightX := Scene.Width - LeftX - 1;
  for Turn in [-1, 1] do
  begin
    Found := False;
    for Seed := 0 to 63 do
    begin
      Route.Initialize(Seed, STATION, 1);
      if Turn * Route.Curvature < 0.005 then Continue;
      Tracks[wtSeed]^.Value := Seed;
      Tracks[wtSpeed]^.Value := 20;
      Pixels := Draw(STATION * 3.6 / 20);
      Check(Abs(SkySlope) <= 1, 'Low-speed curve bank was visible');
      Tracks[wtSpeed]^.Value := 90;
      Pixels := Draw(STATION * 3.6 / 90);
      Check(Turn * SkySlope >= 10, 'High-speed curve bank is weak or points outward');
      SavePNG(Pixels, BANK_IMAGES[Turn > 0]);
      Found := True;
      Break;
    end;
    Check(Found, 'Missing curve for bank test');
  end;
  ResetTracks;
  Writeln('PASS: at 90 km/h the scenery rises on the inside of both turns, at 20 km/h it stays level');
end;

procedure CheckFixtures;
var
  A, B: TPixels;
  Found: Boolean;
begin
  Preset^.Value := Ord(wpOffice);
  Tracks[wtSpeed]^.Value := 0;
  Tracks[wtTraffic]^.Value := 0;
  Found := False;
  for var Seed := 0 to 15 do
  begin
    Tracks[wtSeed]^.Value := Seed;
    A := Draw(0);
    B := Draw(17);
    if Same(A, B) then Continue;
    Check(Same(A, Draw(34)), 'Signal phase did not repeat');
    SavePNG(A, 'signal');
    SavePNG(B, 'signal_other_phase');
    Found := True;
    Break;
  end;
  Check(Found, 'No independent traffic signal cycle was visible');
  Preset^.Value := Ord(wpRoad);
  ResetTracks;
  Writeln('PASS: seeded traffic signal positions and light cycle');
end;

procedure CheckSettingsAndInputs;
var
  A, B: TPixels;
  Track: TDriveTrack;
  Calls, OriginalWidth: Integer;
  UserData: Pointer;
begin
  A := Draw(1.2);
  UserData := Video.UserData;
  Video.UserData := Table^.Func_Create(2);
  Check(Video.UserData <> nil, 'Cannot create a second object instance');
  try
    B := Draw(1.2);
    Check(Same(A, B), 'Same seed rendered differently across instances');
  finally
    Table^.Func_Destroy(2, Video.UserData);
    Video.UserData := UserData;
  end;
  for Track := wtWidth to wtDistance do
  begin
    Tracks[Track]^.Value := TRACKS[Track]^.S;
    Check(not Same(A, Draw(1.2)), 'Setting did not affect the image: ' +
      string(DRIVE_TRACKS[Track].Name));
    Tracks[Track]^.Value := DRIVE_TRACKS[Track].DefaultValue;
    Check(Same(A, Draw(1.2)), 'Timeline seeking or setting restore changed the image');
  end;
  Check(Same(Draw(0), Draw(NaN)), 'Invalid time fallback failed');
  B := Draw(1.0E9);
  Check(Length(B) = Scene.Width * Scene.Height, 'Long timeline did not render');
  for Track := wtForeground to wtForegroundHeight do
  begin
    Tracks[Track]^.Value := Tracks[Track]^.S;
    Check(not Same(A, Draw(1.2)), 'Foreground control had no effect');
    Tracks[Track]^.Value := DRIVE_TRACKS[Track].DefaultValue;
  end;

  OriginalWidth := Scene.Width;
  Check((OutputWidth = OriginalWidth) and (OutputHeight = Scene.Height) and
    (InputCalls = 0), 'Generator did not use the scene size independently of source input');
  Calls := OutputCalls;
  Scene.Width := -1;
  Check(Table^.Func_Proc_Video(@Video) = 0, 'Negative dimensions accepted');
  Scene.Width := 8193;
  Check(Table^.Func_Proc_Video(@Video) = 0, 'Oversized dimensions accepted');
  Check(Table^.Func_Proc_Video(nil) = 0, 'Missing video record accepted');
  Check(OutputCalls = Calls, 'Invalid video input emitted an image');
  Scene.Width := OriginalWidth;
  Video.Scene := nil;
  B := Draw(0);
  Check((OutputWidth = Obj.Width) and (OutputHeight = Obj.Height),
    'Object dimension fallback did not render');
  Video.Scene := @Scene;
  Tracks[wtSpeed]^.Value := DRIVE_TRACKS[wtSpeed].MaxValue;
  Tracks[wtVibration]^.Value := 100;
  Scene.Width := 4096;
  Scene.Height := 2;
  B := Draw(1.2);
  Check(Length(B) = 8192, 'Wide image failed');
  Scene.Width := 2;
  Scene.Height := 1024;
  B := Draw(1.2);
  Check(Length(B) = 2048, 'Tall image failed');
  Scene.Width := 1;
  B := Draw(1.2);
  Check(Length(B) = 1024, 'Single-pixel width failed');
  ResetTracks;
  Writeln('PASS: seed and seek determinism, width, density, distance, dimensions and input validation');
end;

procedure Benchmark;
var
  Clock: TStopwatch;
  I, Speed: Integer;
  Time: Double;
begin
  Scene.Width := 1920;
  Scene.Height := 1080;
  for Speed in [40, 200] do
  begin
    Tracks[wtSpeed]^.Value := Speed;
    Obj.Time := 0;
    Check(Table^.Func_Proc_Video(@Video) = 1, 'Benchmark warm-up failed');
    Clock := TStopwatch.StartNew;
    for I := 1 to 30 do
    begin
      Obj.Time := I / 30;
      Check(Table^.Func_Proc_Video(@Video) = 1, 'Benchmark render failed');
    end;
    Clock.Stop;
    Time := Clock.Elapsed.TotalMilliseconds / 30;
    Writeln(Format('1080p at %d km/h: %.2f ms/frame (includes RGBA copy)', [Speed, Time]));
  end;
end;

var
  Module: HMODULE;
  GetTable: TGetTable;
  Initialize: TInitialize;
  Uninitialize: TUninitialize;
  Required: TRequired;
begin
  try
    if ParamCount > 1 then
    begin
      ImageDirectory := IncludeTrailingPathDelimiter(ExpandFileName(ParamStr(2)));
      ForceDirectories(ImageDirectory);
    end;
    Module := LoadLibrary(PWideChar(ExpandFileName(ParamStr(1))));
    if Module = 0 then RaiseLastOSError;
    try
      GetTable := GetProcAddress(Module, 'GetFilterPluginTable');
      Initialize := GetProcAddress(Module, 'InitializePlugin');
      Uninitialize := GetProcAddress(Module, 'UninitializePlugin');
      Required := GetProcAddress(Module, 'RequiredVersion');
      Check(Assigned(GetTable) and Assigned(Initialize) and Assigned(Required) and
        Assigned(Uninitialize), 'Missing AUF2 exports');
      Check((Required() = 2011600) and (Initialize(2011500) = 0) and
        (Initialize(2011600) = 1), 'Invalid minimum host version');
      try
        Table := GetTable();
        Check((Table <> nil) and (string(Table^.Name) = '走行演出') and
          (string(Table^.Label_) = 'SYNC'), 'Invalid object registration');
        Check((Table^.Flag = FILTER_FLAG_VIDEO or FILTER_FLAG_INPUT or FILTER_FLAG_USERDATA) and
          not Assigned(Table^.Func_Proc_Audio), 'Expected a silent video input object');
        BindItems;
        Scene.Width := 640;
        Scene.Height := 360;
        Obj.Width := 72;
        Obj.Height := 48;
        Video.Object_ := @Obj;
        Video.Scene := @Scene;
        Video.GetImageData := GetImage;
        Video.SetImageData := SetImage;
        Video.UserData := Table^.Func_Create(1);
        Check(Video.UserData <> nil, 'Object creation failed');
        try
          CheckPresets;
          CheckRoute;
          CheckSpeedAndTraffic;
          CheckCurveBank;
          CheckFixtures;
          CheckSettingsAndInputs;
          Benchmark;
        finally
          Table^.Func_Destroy(1, Video.UserData);
        end;
      finally
        Uninitialize();
      end;
    finally
      FreeLibrary(Module);
    end;
  except
    on E: Exception do
    begin
      Writeln(ErrOutput, 'FAIL: ', E.Message);
      Halt(1);
    end;
  end;
end.
