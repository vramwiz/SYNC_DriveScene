unit DriveScene_Road;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 道路断面を奥から描き、手前の坂で遠くの景観を隠す。路面と白線は同じ線形に従う。

interface

uses DriveScene_Geometry, DriveScene_Settings, DriveScene_Landscape;

// Z0 から 1 区間分の路面と路肩を、可視距離で切って描く。呼出側は遠い区間から処理する。
procedure DrawDriveSurface(const View: TDriveView; const Settings: TDriveSettings;
  const Palette: TDrivePalette; Z0: Double);
// 同じ道路座標を用い、路面の描画後に中央線と外側線を重ねる。
procedure DrawLaneMarks(const View: TDriveView; Preset: TDrivePreset;
  const Palette: TDrivePalette; Z0: Double);

implementation

uses System.Math, AviUtl2FilterTypes, DriveScene_Raster;

procedure DrawDriveSurface(const View: TDriveView; const Settings: TDriveSettings;
  const Palette: TDrivePalette; Z0: Double);
var
  PavedTunnel: Boolean;
  Outer: Double;
  Road, Shoulder, Land: TPIXEL_RGBA;

  procedure Strip(NearZ, FarZ: Double);
  var
    NearCenter, FarCenter: TDrivePoint;
    NearScale, FarScale, T, Center, Scale, Depth, Left, Right: Double;
    RoadInk, ShoulderInk, LandInk: TPIXEL_RGBA;
    Y: Integer;
  begin
    NearZ := Max(DRIVE_NEAR, NearZ);
    FarZ := Min(View.Distance, FarZ);
    if FarZ <= NearZ then Exit;
    NearCenter := View.Project(0, 0, NearZ);
    FarCenter := View.Project(0, 0, FarZ);
    if NearCenter.Y <= FarCenter.Y then Exit;
    NearScale := View.Focal / NearZ;
    FarScale := View.Focal / FarZ;
    for Y := Max(0, Ceil(FarCenter.Y - 0.5))
      to Min(View.Raster.Height, Ceil(NearCenter.Y - 0.5)) - 1 do
    begin
      T := (Y + 0.5 - FarCenter.Y) / (NearCenter.Y - FarCenter.Y);
      Center := FarCenter.X + T * (NearCenter.X - FarCenter.X);
      Scale := FarScale + T * (NearScale - FarScale);
      Depth := View.Focal / Scale;
      RoadInk := View.DistantInk(Shade(Road, 0.91 + 0.11 * Smooth01(Depth / 18)), Depth);
      ShoulderInk := View.DistantInk(Shoulder, Depth);
      if Settings.Background then
      begin
        RoadInk.A := 255;
        ShoulderInk.A := 255;
      end;
      Left := Center - View.RoadHalf * Scale;
      Right := Center + View.RoadHalf * Scale;
      if not PavedTunnel then
      begin
        LandInk := View.DistantInk(Land, Depth);
        if Settings.Background then LandInk.A := 255;
        View.Raster.Span(Y, 0, Center - Outer * Scale, LandInk);
        View.Raster.Span(Y, Center + Outer * Scale, View.Raster.Width, LandInk);
        View.Raster.Span(Y, Center - Outer * Scale, Left, ShoulderInk);
        View.Raster.Span(Y, Right, Center + Outer * Scale, ShoulderInk);
      end;
      View.Raster.Span(Y, Left, Right, RoadInk);
    end;
  end;

begin
  PavedTunnel := Settings.Preset = wpTunnel;
  Outer := View.RoadHalf + Max(0.38, View.SidewalkWidth);
  Road := Color(Palette.Road);
  Shoulder := Color(Palette.Shoulder);
  Land := Color(Palette.Land);
  Strip(Z0 + DRIVE_CELL * 0.5, Z0 + DRIVE_CELL);
  Strip(Z0, Z0 + DRIVE_CELL * 0.5);
end;

procedure DrawLaneMarks(const View: TDriveView; Preset: TDrivePreset;
  const Palette: TDrivePalette; Z0: Double);
var
  Ink: TPIXEL_RGBA;
  Z, Z1, X, Opacity: Double;
  Side: Integer;
begin
  // 未舗装路では路面色に合わせて車線の境目を控えめにする。
  Opacity := 0.91;
  if Preset in [wpCountry, wpMountain, wpEmbankment] then Opacity := 0.48;
  if Preset = wpTunnel then Opacity := 0.80;
  Z := Z0 + 0.38;
  Z1 := Min(View.Distance, Z0 + DRIVE_CELL);
  if Z < Z1 then
  begin
    Ink := View.DistantInk(Color(Palette.Accent), Z + 0.8, Opacity);
    View.Ground(-0.055, 0.055, Z, Min(Z1, Z + 1.95), Ink);
  end;
  if Preset in [wpCountry, wpMountain, wpEmbankment] then Exit;
  Ink := View.DistantInk(Color(Palette.Accent), Z0 + DRIVE_CELL * 0.5, Opacity * 0.86);
  for Side in [-1, 1] do
  begin
    X := Side * (View.RoadHalf - 0.17);
    View.Ground(X - 0.042, X + 0.042, Z0, Z1, Ink);
  end;
end;

end.
