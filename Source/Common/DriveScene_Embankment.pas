unit DriveScene_Embankment;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 川沿いの土手を描く。前後は道の左に川、横移動は手前に川を置く。

interface

uses DriveScene_Geometry, DriveScene_Landscape, DriveScene_Settings;

// 奥から順に受け取った 1 区間へ、水面、斜面、右岸の樹木を重ねる。
procedure DrawEmbankmentCell(const View: TDriveView; const Settings: TDriveSettings;
  const Palette: TDrivePalette; Index: Integer; Z0: Double);
// 画面下端まで水面を描き、Travel に合わせて水面模様と奥の樹木を横へ移動する。
procedure DrawEmbankmentSide(const View: TDriveView; const Settings: TDriveSettings;
  const Palette: TDrivePalette; Travel: Double);

implementation

uses System.Math, AviUtl2FilterTypes, DriveScene_Raster;

const
  WATER_Y = -0.65;
  WATER_COLOR = $7A979E;
  WATER_LIGHT = $BACAC7;

procedure DrawEmbankmentCell(const View: TDriveView; const Settings: TDriveSettings;
  const Palette: TDrivePalette; Index: Integer; Z0: Double);
var
  Water, Grass, Ink: TPIXEL_RGBA;
  Z1, Shore, Opposite, Half, X, Z, Width, Variant: Double;
  I, Channel: Integer;
begin
  Z1 := Min(View.Distance, Z0 + DRIVE_CELL);
  if Z1 <= DRIVE_NEAR then Exit;
  Half := View.RoadHalf;
  Shore := -Half - 1.72;
  Opposite := Shore - 16;
  Water := View.DistantInk(Color(WATER_COLOR), (Z0 + Z1) * 0.5);
  Grass := View.DistantInk(Color(Palette.Land), (Z0 + Z1) * 0.5);
  View.Ground(Opposite, Shore, Z0, Z1, Water, WATER_Y);
  View.Face([World(Opposite - 2.4, 0, Z0), World(Opposite, WATER_Y, Z0),
    World(Opposite, WATER_Y, Z1), World(Opposite - 2.4, 0, Z1)], Shade(Grass, 0.82));
  View.Face([World(Shore, WATER_Y, Z0), World(-Half - 0.24, 0, Z0),
    World(-Half - 0.24, 0, Z1), World(Shore, WATER_Y, Z1)], Shade(Grass, 0.87));
  View.Ground(Shore - 0.10, Shore + 0.05, Z0, Z1, Shade(Grass, 0.74), WATER_Y);
  for I := 0 to 11 do
  begin
    Channel := 1007 + I * 4;
    Variant := SceneNoise(View.Seed, Index, Channel);
    Z := Z0 + (Z1 - Z0) * (0.10 + 0.81 * Variant);
    X := Shore - 0.3 - SceneNoise(View.Seed, Index, Channel + 1) * 15.0;
    Width := 0.22 + SceneNoise(View.Seed, Index, Channel + 2) * 0.84;
    Ink := View.DistantInk(Color(WATER_LIGHT), Z, 0.19 + Variant * 0.27);
    View.Ground(X - Width, Min(Shore - 0.1, X + Width), Z, Z + 0.047, Ink, WATER_Y + 0.003);
    if I < 5 then
    begin
      X := Half * (SceneNoise(View.Seed, Index, Channel + 3) * 1.66 - 0.83);
      Ink := View.DistantInk(Shade(Color(Palette.Road), 0.83 + Variant * 0.30), Z, 0.58);
      View.Ground(X - 0.12, X + 0.11, Z, Z + 0.05, Ink);
    end;
  end;
  for I := 3 downto 0 do
  begin
    Channel := 1067 + I * 3;
    Variant := SceneNoise(View.Seed, Index, Channel);
    if Variant >= Settings.Density * 0.01 * (1.44 - I * 0.20) then Continue;
    X := Half + 0.74 + I * 1.35 + SceneNoise(View.Seed, Index, Channel + 1) * 0.90;
    Z := Z0 + (Z1 - Z0) * (0.12 + 0.75 * SceneNoise(View.Seed, Index, Channel + 2));
    if (Z >= DRIVE_NEAR) and (Abs(View.Lateral(X, Z)) < Z * View.CenterX / View.Focal + 3) then
      DrawTree(View, X, Z, 2.72 + Variant * 3.15, 1.65 + Variant * 1.65, Variant, Palette);
  end;
end;

procedure DrawEmbankmentSide(const View: TDriveView; const Settings: TDriveSettings;
  const Palette: TDrivePalette; Travel: Double);
const
  WATER_DEPTH = 4.95;
  PATH_START = 5.90;
var
  Strip: TDriveStrip;
  Water, Grass, LitGrass, Path, Ink: TPIXEL_RGBA;
  EndPath, WaterLine, NearPath, FarPath, Z, X, Width, Variant: Double;
  Y, Row, I, Channel: Integer;
begin
  if Settings.Background then DrawBackdrop(View, wpEmbankment, Palette);
  Water := View.AmbientInk(Color(WATER_COLOR));
  Grass := Color(Palette.Land);
  LitGrass := View.AmbientInk(Grass);
  Path := View.AmbientInk(Color(Palette.Road));
  EndPath := PATH_START + View.RoadHalf * 1.55;
  WaterLine := View.Horizon + (View.EyeY - WATER_Y) * View.Focal / WATER_DEPTH;
  NearPath := View.Horizon + View.EyeY * View.Focal / PATH_START;
  FarPath := View.Horizon + View.EyeY * View.Focal / EndPath;
  for Y := Max(0, Ceil(View.Horizon + View.EyeY * View.Focal / View.Distance - 0.5))
    to View.Raster.Height - 1 do
  begin
    Z := View.EyeY * View.Focal / (Y + 0.5 - View.Horizon);
    if Y + 0.5 >= WaterLine then
      Ink := Shade(Water, 1.03 - 0.15 * (Y / View.Raster.Height))
    else if Y + 0.5 > NearPath then
      Ink := Shade(LitGrass, 0.87 + 0.12 * (WaterLine - Y) / Max(1, WaterLine - NearPath))
    else if Y + 0.5 >= FarPath then
      Ink := Path
    else
      Ink := View.DistantInk(Grass, Z);
    View.Raster.Span(Y, 0, View.Raster.Width, Ink);
  end;

  for Row := 0 to 2 do
  begin
    Strip := VisibleStrip(View, Travel, WATER_DEPTH, 1.65);
    Channel := 1095 + Row * 3;
    for I := Strip.First to Strip.Last do
    begin
      Variant := SceneNoise(View.Seed, I, Channel);
      X := Strip.X(I) + Variant * 0.9;
      Z := WATER_DEPTH - 0.33 - Row * 0.82 - SceneNoise(View.Seed, I, Channel + 1) * 0.7;
      Width := 0.12 + SceneNoise(View.Seed, I, Channel + 2) * 0.85;
      Ink := View.DistantInk(Color(WATER_LIGHT), Z, 0.25 + Variant * 0.26);
      View.Ground(X - Width, X + Width, Z, Z + 0.032, Ink, WATER_Y + 0.002);
    end;
  end;

  for Row := 2 downto 0 do
  begin
    Z := EndPath + 1.35 + Row * 4.25;
    if Z >= View.Distance then Continue;
    Strip := VisibleStrip(View, Travel, Z, 2.85);
    Channel := 1120 + Row * 3;
    for I := Strip.First to Strip.Last do
    begin
      Variant := SceneNoise(View.Seed, I, Channel);
      if Variant >= Settings.Density * 0.01 * (1.25 - Row * 0.14) then Continue;
      X := Strip.X(I) + SceneNoise(View.Seed, I, Channel + 1) * 1.7;
      Width := 1.67 + SceneNoise(View.Seed, I, Channel + 2) * 1.15;
      DrawTree(View, X, Z, 3.25 + Width * 0.72, Width, Variant, Palette);
    end;
  end;
end;

end.
