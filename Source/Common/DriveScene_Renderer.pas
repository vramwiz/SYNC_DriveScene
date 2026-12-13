unit DriveScene_Renderer;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// オブジェクト内の秒数から視点を求め、背景レイヤーを時刻に依存して描画する。

interface

uses AviUtl2FilterTypes, DriveScene_Settings, DriveScene_Raster;

type
  TDriveRenderer = class
  private
    FFrame, FBefore, FAfter: TDriveRaster;
    // 1 回の露光を Raster に描き、カメラ位置での水平曲率を返す。
    function DrawFrame(Raster: TDriveRaster; Width, Height: Integer; Time: Double;
      const Settings: TDriveSettings): Double;
  public
    constructor Create;
    destructor Destroy; override;
    // 検証済みのシーン寸法とローカル時刻を受け取る。RGBA は次の描画まで描画器が保持する。
    function Render(Width, Height: Integer; Time: Double; const Settings: TDriveSettings): PPIXEL_RGBA;
  end;

implementation

uses System.Math, DriveScene_Geometry, DriveScene_Landscape, DriveScene_SideView,
  DriveScene_PedestrianTunnel, DriveScene_Mountain, DriveScene_Embankment, DriveScene_Route,
  DriveScene_Road, DriveScene_Traffic;

const
  DRIVE_DEFAULT_EYE_HEIGHT = 1.55;
  DRIVE_FOREGROUND_HEIGHT_SPAN = 0.75;
  DRIVE_MAX_BANK = 8 * (Pi / 180);
  DRIVE_BANK_RESPONSE = 4.0; // m/s²

constructor TDriveRenderer.Create;
begin
  inherited;
  FFrame := TDriveRaster.Create;
end;

destructor TDriveRenderer.Destroy;
begin
  FAfter.Free;
  FBefore.Free;
  FFrame.Free;
  inherited;
end;

function TDriveRenderer.DrawFrame(Raster: TDriveRaster; Width, Height: Integer; Time: Double;
  const Settings: TDriveSettings): Double;
var
  View: TDriveView;
  Palette: TDrivePalette;
  Traffic: TDriveTraffic;
  Travel, Z0, WidthScale, OffsetSpan, ShapeScale, OpposingLane: Double;
  First, Last, Index, Direction, LaneSide, CarIndex: Integer;
  RoadView: Boolean;
begin
  Result := 0;
  Raster.Clear(Width, Height);
  View := Default(TDriveView);
  Palette := DRIVE_PALETTES[Settings.Preset];
  View.Raster := Raster;
  View.CenterX := Width * 0.5;
  View.Horizon := Height * 0.42;
  View.Focal := Height * 0.76;
  WidthScale := Settings.Width * 0.01;
  View.RoadHalf := Palette.HalfWidth * WidthScale;
  View.SidewalkWidth := Palette.SidewalkWidth * (0.7 + 0.3 * WidthScale);
  // 横構図と通路の視点を配置する。道路の前後構図は下で自車線を基準にする。
  if View.SidewalkWidth > 0 then
    OffsetSpan := View.RoadHalf + View.SidewalkWidth * 0.5
  else
    OffsetSpan := View.RoadHalf * 0.25;
  View.EyeX := -Settings.Foreground * 0.01 * OffsetSpan;
  // 正の値で手前の描画位置を上げる。投影中心は動かさない。
  View.EyeY := DRIVE_DEFAULT_EYE_HEIGHT - Settings.ForegroundHeight * 0.01 * DRIVE_FOREGROUND_HEIGHT_SPAN;
  View.Distance := Settings.Distance;
  View.Seed := Settings.Seed;
  View.SkyColor := Color(Palette.Sky);
  View.FogColor := Color(Palette.Horizon);
  if not IsInterior(Settings.Preset) then SetOutdoorLight(View, Settings.TimeOfDay);
  Travel := Time * (Settings.Speed / 3.6);
  if Settings.Direction in [wdRight, wdLeft] then
  begin
    View.Advance := 0;
    if Settings.Direction = wdRight then Travel := -Travel;
    case Settings.Preset of
      wpPedestrianTunnel: DrawPedestrianTunnelSide(View, Palette, Travel);
      wpEmbankment: DrawEmbankmentSide(View, Settings, Palette, Travel);
    else
      DrawSideView(View, Settings, Palette, Travel);
    end;
    Exit;
  end;
  Direction := 1 - 2 * Ord(Settings.Direction = wdFar);
  // 時刻だけから世界座標を求める。シークや前後の露光で状態を積算しない。
  View.Advance := Frac(Travel * Direction / DRIVE_ROUTE_PERIOD) * DRIVE_ROUTE_PERIOD;
  if Settings.Preset = wpPedestrianTunnel then
  begin
    DrawPedestrianTunnel(View, Palette, Settings.Background);
    Exit;
  end;
  RoadView := Settings.Preset <> wpSchool;
  Traffic.Count := 0;
  LaneSide := 1 - 2 * Ord(Settings.TrafficSide = tsLeft);
  OpposingLane := 0;
  if RoadView then
  begin
    // 幅の下限でも乗用車が対面通行できるように、道路だけ実幅を広げる。
    View.RoadHalf := 2.26 + (Max(2.90, Palette.HalfWidth) - 2.26) * (Settings.Width - 45) / 55;
    // 奥への移動は後方の景色を見る構図になり、画面上の左右の車線が入れ替わる。
    View.EyeX := View.RoadHalf * (LaneSide * Direction * 0.5 - Settings.Foreground * 0.003);
    OpposingLane := -LaneSide * Direction * View.RoadHalf * 0.5;
    ShapeScale := 1;
    case Settings.Preset of
      wpMountain: ShapeScale := 1.20;
      wpTunnel: ShapeScale := 0.35;
    end;
    View.Route.Initialize(View.Seed, View.Advance, ShapeScale);
    Result := View.Route.Curvature;
    Traffic := CollectTraffic(View, Settings.Traffic, Direction, Time);
  end;
  if Settings.Background then DrawBackdrop(View, Settings.Preset, Palette);
  if not RoadView then DrawGround(View, Settings.Preset, Palette);
  // 柵や建物の奥端が隣の区間にまたがる場合は手前の区間も評価する。
  First := Floor((View.Advance + DRIVE_NEAR) / DRIVE_CELL) - 1;
  Last := Floor((View.Advance + View.Distance) / DRIVE_CELL);
  CarIndex := 0;
  for Index := Last downto First do
  begin
    Z0 := Index * DRIVE_CELL - View.Advance;
    if RoadView then
    begin
      DrawDriveSurface(View, Settings, Palette, Z0);
      DrawLaneMarks(View, Settings.Preset, Palette, Z0);
    end;
    case Settings.Preset of
      wpMountain: DrawMountainCell(View, Settings, Palette, Index, Z0);
      wpEmbankment: DrawEmbankmentCell(View, Settings, Palette, Index, Z0);
    else
      DrawLandscapeCell(View, Settings, Palette, Index, Z0);
    end;
    if RoadView then
    begin
      DrawRoadFixture(View, Settings.Preset, Index, LaneSide, Z0);
      while CarIndex < Traffic.Count do
      begin
        if Traffic.Items[CarIndex].Depth < Z0 then Break;
        DrawVehicle(View, Traffic.Items[CarIndex], OpposingLane, Direction < 0);
        Inc(CarIndex);
      end;
    end;
  end;
end;

function TDriveRenderer.Render(Width, Height: Integer; Time: Double;
  const Settings: TDriveSettings): PPIXEL_RGBA;
var
  Offset, Speed, Curvature, LateralAcceleration, Angle, Phase, Shake, ShiftX, ShiftY: Double;
begin
  if IsNan(Time) or IsInfinite(Time) then Time := 0;
  Time := EnsureRange(Time, 0.0, 1.0E9);
  Speed := Settings.Speed / 3.6;
  Curvature := DrawFrame(FFrame, Width, Height, Time, Settings);
  Offset := 0.028 * Smooth01((Settings.Speed - 48) / 152);
  // 画素上でほとんど差が出ない短い露光は追加描画を省く。
  if Offset * Speed >= 0.04 then
  begin
    if FBefore = nil then FBefore := TDriveRaster.Create;
    if FAfter = nil then FAfter := TDriveRaster.Create;
    // 最初のフレームでも左右対称の露光にするため、連続景観を開始時刻の直前まで評価する。
    DrawFrame(FBefore, Width, Height, Time - Offset, Settings);
    DrawFrame(FAfter, Width, Height, Time + Offset, Settings);
    FFrame.AverageExposure(FBefore, FAfter);
  end;
  Result := FFrame.Data;
  if (Settings.Speed = 0) or (Width < 2) or (Height < 2) then Exit;

  // カメラをカーブの内側へ倒した見え方にする。右カーブでは背景の右側が上がる。
  // 低速では傾きを抑え、横加速度が大きいときは上限へ滑らかに近づける。
  LateralAcceleration := Curvature * Sqr(Speed);
  Angle := -DRIVE_MAX_BANK * Smooth01((Speed - 7) / 12) * LateralAcceleration /
    Sqrt(Sqr(DRIVE_BANK_RESPONSE) + Sqr(LateralAcceleration));
  // 振動の位相は走行距離に沿って進む。
  Phase := Time * Speed + 2 * Pi * SceneNoise(Settings.Seed, 0, 398);
  Shake := Height * 0.012 * Settings.Vibration * 0.01 * Smooth01(Speed / 27);
  ShiftX := Shake * (0.35 * Sin(Phase * 1.18) + 0.12 * Sin(Phase * 3.75));
  ShiftY := Shake * (0.65 * Sin(Phase * 2.33) + 0.31 * Cos(Phase * 4.14));
  if (Abs(Angle) >= 0.00015) or (Abs(ShiftX) + Abs(ShiftY) >= 0.06) then
  begin
    if FBefore = nil then FBefore := TDriveRaster.Create;
    FBefore.TransformFrom(FFrame, Angle, ShiftX, ShiftY);
    Result := FBefore.Data;
  end;
end;

end.
