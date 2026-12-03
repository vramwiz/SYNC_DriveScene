unit DriveScene_SideView;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 横から見た道・通路と、距離ごとに異なる速さで横へ流れる景観を描く。

interface

uses DriveScene_Settings, DriveScene_Geometry, DriveScene_Landscape;

// 手前から奥に水平な地面の帯を置く。Travel は視点の横方向の移動距離。
procedure DrawSideView(const View: TDriveView; const Settings: TDriveSettings;
  const Palette: TDrivePalette; Travel: Double);

implementation

uses System.Math, AviUtl2FilterTypes, DriveScene_Raster, DriveScene_Mountain;

type
  TSideRoad = record
    NearEdge, FarEdge, FarShoulder: Double;
  end;

procedure GroundStripe(const View: TDriveView; Z0, Z1: Double; const Ink: TPIXEL_RGBA);
var
  HalfWidth: Double;
begin
  HalfWidth := View.CenterX * Z1 / View.Focal + 1;
  View.Ground(View.EyeX - HalfWidth, View.EyeX + HalfWidth, Z0, Z1, Ink);
end;

procedure DrawPaving(const View: TDriveView; Travel, Z0, Z1: Double; const Pavement: TPIXEL_RGBA);
var
  Strip: TDriveStrip;
  Index: Integer;
  X, CenterZ: Double;
  Ink: TPIXEL_RGBA;
begin
  CenterZ := (Z0 + Z1) * 0.5;
  Ink := View.DistantInk(Shade(Pavement, 0.78), CenterZ, 0.58);
  GroundStripe(View, CenterZ - 0.012, CenterZ + 0.012, Ink);
  Strip := VisibleStrip(View, Travel, Z1, 1.55);
  for Index := Strip.First to Strip.Last do
  begin
    X := Strip.X(Index);
    View.Ground(X - 0.012, X + 0.012, Z0, CenterZ, Ink);
    View.Ground(X + 0.76, X + 0.78, CenterZ, Z1, Ink);
  end;
end;

procedure DrawSideGround(const View: TDriveView; const Palette: TDrivePalette; const Road: TSideRoad;
  HasSidewalk: Boolean);
var
  Street, Pavement, Verge, Surface: TPIXEL_RGBA;
  Z: Double;
  Y: Integer;
begin
  Street := Color(Palette.Road);
  Pavement := Color(Palette.Shoulder);
  Verge := Color(Palette.Land);
  for Y := Max(0, Ceil(View.Horizon + View.EyeY * View.Focal / View.Distance - 0.5))
    to View.Raster.Height - 1 do
  begin
    Z := View.EyeY * View.Focal / (Y + 0.5 - View.Horizon);
    if Z > Road.FarShoulder then
      Surface := Shade(Verge, 1 - 0.07 * Smooth01((Z - Road.FarShoulder) / 15))
    else if HasSidewalk and ((Z < Road.NearEdge) or (Z > Road.FarEdge)) then
      Surface := Pavement
    else if Z > Road.FarEdge then
      Surface := Shade(Verge, 0.91)
    else
      Surface := Shade(Street, 0.92 + 0.08 * Smooth01(Z / 12));
    View.Raster.Span(Y, 0, View.Raster.Width, View.DistantInk(Surface, Z));
  end;
end;

procedure DrawSideRoadDetails(const View: TDriveView; Preset: TDrivePreset;
  const Palette: TDrivePalette; const Road: TSideRoad; Travel: Double);
var
  Strip: TDriveStrip;
  Ink: TPIXEL_RGBA;
  X, Z: Double;
  Index: Integer;
begin
  if View.SidewalkWidth > 0 then
  begin
    Ink := Shade(Color(Palette.Shoulder), 1.24);
    GroundStripe(View, Road.NearEdge - 0.07, Road.NearEdge + 0.05, View.DistantInk(Ink, Road.NearEdge));
    GroundStripe(View, Road.FarEdge - 0.07, Road.FarEdge + 0.07, View.DistantInk(Ink, Road.FarEdge));
    DrawPaving(View, Travel, 0.90, Road.NearEdge - 0.07, Color(Palette.Shoulder));
    DrawPaving(View, Travel, Road.FarEdge + 0.08, Road.FarShoulder, Color(Palette.Shoulder));
  end;
  if Preset in [wpRoad, wpOffice] then
  begin
    Z := (Road.NearEdge + Road.FarEdge) * 0.5;
    Ink := View.DistantInk(Color(Palette.Accent), Z);
    Strip := VisibleStrip(View, Travel, Z, DRIVE_CELL);
    for Index := Strip.First to Strip.Last do
    begin
      X := Strip.X(Index);
      View.Ground(X + 0.25, X + 2.32, Z - 0.048, Z + 0.048, Ink);
    end;
  end
  else
  begin
    Z := Road.FarEdge;
    Strip := VisibleStrip(View, Travel, Z, 2.5);
    for Index := Strip.First to Strip.Last do
    begin
      X := Strip.X(Index);
      Z := Road.NearEdge + (Road.FarEdge - Road.NearEdge) *
        (0.20 + 0.67 * SceneNoise(View.Seed, Index, 403));
      Ink := View.DistantInk(Shade(Color(Palette.Road), 0.81), Z, 0.50);
      View.Ground(X, X + 0.29 + SceneNoise(View.Seed, Index, 404) * 0.36, Z, Z + 0.036, Ink);
    end;
  end;
end;

procedure DrawSideScenery(const View: TDriveView; const Settings: TDriveSettings;
  const Palette: TDrivePalette; const Road: TSideRoad; Travel: Double);
var
  Strip: TDriveStrip;
  X, Z, Depth, Interval, Form, Presence, Density: Double;
  Row, Index, Channel: Integer;
  Built: Boolean;
begin
  Built := Settings.Preset in [wpResidential, wpShopping, wpOffice];
  Density := Settings.Density * 0.01;
  if Settings.Preset = wpOffice then Density := Min(1, Density * 1.12);
  for Row := 2 downto 0 do
  begin
    Depth := Road.FarShoulder + 0.86 + Row * 5.75;
    if Depth >= View.Distance then Continue;
    if Settings.Preset = wpOffice then Interval := 3.80
    else if Built then Interval := 4.5
    else Interval := 3.6;
    Strip := VisibleStrip(View, Travel, Depth + 2.8, Interval);
    Channel := 445 + Row * 4;
    for Index := Strip.First to Strip.Last do
    begin
      Presence := SceneNoise(View.Seed, Index, Channel);
      if Presence >= Density then Continue;
      Form := SceneNoise(View.Seed, Index, Channel + 1);
      X := Strip.X(Index) + (SceneNoise(View.Seed, Index, Channel + 2) - 0.5) * 0.95;
      Z := Depth + SceneNoise(View.Seed, Index, Channel + 3) * 0.38;
      if Built then
        DrawBuilding(View, Settings.Preset, Palette, X, Z, Form)
      else
        DrawTree(View, X, Z, 2.75 + 2.40 * Form, 1.45 + 1.48 * Form, Form, Palette,
          Settings.Preset = wpRoad);
    end;
  end;
end;

procedure DrawFieldFence(const View: TDriveView; const Palette: TDrivePalette; Depth, Travel: Double);
var
  Ink: TPIXEL_RGBA;
  Strip: TDriveStrip;
  Index: Integer;
  X, HalfWidth: Double;
begin
  Ink := View.DistantInk(Color(Palette.Trim), Depth);
  HalfWidth := View.CenterX * Depth / View.Focal + 1;
  View.Front(View.EyeX - HalfWidth, View.EyeX + HalfWidth, 0.30, 0.39, Depth, Ink);
  View.Front(View.EyeX - HalfWidth, View.EyeX + HalfWidth, 0.61, 0.70, Depth, Ink);
  Ink := Shade(Ink, 1.12);
  Strip := VisibleStrip(View, Travel, Depth, 2.5);
  for Index := Strip.First to Strip.Last do
  begin
    X := Strip.X(Index);
    View.Front(X - 0.065, X + 0.065, 0, 0.83, Depth, Ink);
  end;
end;

procedure DrawSideInterior(const View: TDriveView; const Settings: TDriveSettings;
  const Palette: TDrivePalette; Travel: Double);
var
  Strip: TDriveStrip;
  Wall, Ceiling, Floor, Trim, Surface, Frame, Panel, Light, LowerWall: TPIXEL_RGBA;
  Depth, Top, WallY, X, WindowX, PanelX, Variety: Double;
  Y, Index, Mullion: Integer;
  Tunnel: Boolean;
begin
  Tunnel := Settings.Preset = wpTunnel;
  Depth := 3.85 + View.RoadHalf * 0.95;
  Top := 3.25;
  if Tunnel then Top := 3.72;
  Wall := Color(Palette.Structure);
  Ceiling := Color(Palette.Sky);
  LowerWall := Color(Palette.Shoulder);
  Floor := Color(Palette.Road);
  Trim := Color(Palette.Trim);
  for Y := 0 to View.Raster.Height - 1 do
  begin
    WallY := View.EyeY - (Y + 0.5 - View.Horizon) * Depth / View.Focal;
    if WallY < 0 then Surface := Floor
    else if WallY < 0.10 then Surface := Trim
    else if WallY < 0.92 then Surface := LowerWall
    else if WallY < 0.96 then Surface := Shade(Trim, 1.10)
    else if WallY < Top - 0.10 then Surface := Wall
    else if WallY < Top then Surface := Shade(Wall, 0.88)
    else Surface := Ceiling;
    View.Raster.Span(Y, 0, View.Raster.Width, Surface);
  end;

  DrawPaving(View, Travel, 0.90, Depth - 0.02, Floor);
  Light := Color(Palette.Accent);
  Strip := VisibleStrip(View, Travel, Depth, 4.7);
  for Index := Strip.First to Strip.Last do
  begin
    X := Strip.X(Index);
    View.Front(X - 0.095, X + 0.095, 0, Top, Depth, Shade(Wall, 1.16));
    View.Front(X + 0.095, X + 0.17, 0, Top, Depth, Shade(Wall, 0.79));
    if Tunnel then
    begin
      Frame := Shade(Ceiling, 0.67);
      Light := Color(TunnelLampColor(Index, 0));
    end
    else Frame := Color(SCHOOL_FRAME);
    View.Ground(X + 1.0, X + 3.62, Depth * 0.64, Depth * 0.77, Frame, Top - 0.02);
    View.Ground(X + 1.10, X + 3.52, Depth * 0.65, Depth * 0.76, Light, Top - 0.03);
    if SceneNoise(View.Seed, Index, 472) >= Settings.Density * 0.01 then Continue;
    Variety := SceneNoise(View.Seed, Index, 473);
    if Tunnel then
    begin
      PanelX := X + 2.06;
      View.Front(PanelX, PanelX + 0.56, TUNNEL_PANEL_BOTTOM, TUNNEL_PANEL_TOP, Depth,
        Shade(Wall, 0.78));
      View.Front(PanelX + 0.035, PanelX + 0.525, TUNNEL_PANEL_BOTTOM + 0.035,
        TUNNEL_PANEL_TOP - 0.035, Depth, Shade(Wall, 0.96));
      View.Front(PanelX + 0.37, PanelX + 0.43, 1.45, 1.51, Depth, Color(TUNNEL_PANEL_INDICATOR));
    end
    else if Variety < 0.38 then
    begin
      View.Front(X + 1.06, X + 2.69, 0, 2.47, Depth, Color(SCHOOL_FRAME));
      View.Front(X + 1.14, X + 2.62, 0.04, 2.36, Depth, Color(SCHOOL_DOOR));
      View.Front(X + 2.37, X + 2.49, 0.95, 1.00, Depth, Shade(Trim, 1.15));
    end
    else
    begin
      Frame := Color(SCHOOL_FRAME);
      Panel := Tint(Color(SCHOOL_GLASS), Color($F2F4EE), Variety * 0.45);
      View.Front(X + 0.87, X + 3.72, 1.03, 2.48, Depth, Frame);
      View.Front(X + 0.94, X + 3.65, 1.11, 2.40, Depth, Panel);
      for Mullion := 1 to 2 do
      begin
        WindowX := X + 0.94 + Mullion * 0.905;
        View.Front(WindowX - 0.027, WindowX + 0.027, 1.10, 2.41, Depth, Frame);
      end;
    end;
  end;
end;

procedure DrawSideView(const View: TDriveView; const Settings: TDriveSettings;
  const Palette: TDrivePalette; Travel: Double);
var
  Road: TSideRoad;
  HasSidewalk: Boolean;
begin
  if IsInterior(Settings.Preset) then
  begin
    DrawSideInterior(View, Settings, Palette, Travel);
    Exit;
  end;
  HasSidewalk := View.SidewalkWidth > 0;
  if HasSidewalk then
  begin
    Road.NearEdge := 2.2 + View.SidewalkWidth * 0.65;
    Road.FarEdge := Road.NearEdge + View.RoadHalf * 1.50;
    Road.FarShoulder := Road.FarEdge + View.SidewalkWidth;
  end
  else
  begin
    Road.NearEdge := 0;
    Road.FarEdge := 2.8 + View.RoadHalf * 1.40;
    Road.FarShoulder := Road.FarEdge + 0.42;
  end;
  if Settings.Background then DrawBackdrop(View, Settings.Preset, Palette);
  DrawSideGround(View, Palette, Road, HasSidewalk);
  DrawSideRoadDetails(View, Settings.Preset, Palette, Road, Travel);
  if Settings.Preset = wpMountain then
    DrawMountainSide(View, Settings, Palette, Road.FarShoulder, Travel)
  else
    DrawSideScenery(View, Settings, Palette, Road, Travel);
  if Settings.Preset = wpCountry then DrawFieldFence(View, Palette, Road.FarShoulder, Travel);
end;

end.
