unit DriveScene_PedestrianTunnel;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 歩行者用トンネルの波形鋼板、タイル、等間隔の蛍光灯とその照明を描く。

interface

uses DriveScene_Geometry, DriveScene_Landscape;

// Advance 済みの視点から前後移動、Travel から横移動を描く。
procedure DrawPedestrianTunnel(const View: TDriveView; const Palette: TDrivePalette; Background: Boolean);
procedure DrawPedestrianTunnelSide(const View: TDriveView; const Palette: TDrivePalette; Travel: Double);

implementation

uses System.Math, AviUtl2FilterTypes, DriveScene_Raster, DriveScene_Settings;

const
  TILE_WALL = 1.10;
  ARCH_RISE = 1.55;
  CEILING = TILE_WALL + ARCH_RISE;
  ARCH_PANELS = 20;
  BAY_SLICES = 10;
  SLICE_LENGTH = DRIVE_CELL / BAY_SLICES;
  LAMP_CENTER = DRIVE_CELL * 0.5;
  TILE_COLUMNS = 6;

type
  TArchPoint = record
    X, Y, Metal: Double;
  end;
  TArch = array[0..ARCH_PANELS] of TArchPoint;

procedure MakeArch(Radius: Double; out Arch: TArch);
var
  I: Integer;
  Angle: Double;
begin
  for I := 0 to ARCH_PANELS do
  begin
    Angle := Pi * I / ARCH_PANELS;
    Arch[I].X := Radius * Cos(Angle);
    Arch[I].Y := TILE_WALL + ARCH_RISE * Sin(Angle);
    Arch[I].Metal := 0.88 + 0.14 * Sin(Angle) + 0.055 * Cos(Angle);
  end;
end;

function LampLevel(Along: Double): Double;
var
  Phase: Double;
begin
  // ワールド座標を使い、前後・横のどちらでも灯具と足元の明暗を同じ周期に固定する。
  Phase := Abs(WrapPosition(Along, DRIVE_CELL) - LAMP_CENTER) / LAMP_CENTER;
  Result := 0.78 + 0.29 * (1 - Smooth01(Phase));
end;

procedure DrawLamp(const View: TDriveView; const Palette: TDrivePalette; X, Z: Double; AlongScreen: Boolean);

  procedure Fixture(Y, HalfWidth, HalfLength: Double; const Ink: TPIXEL_RGBA);
  const
    CAP = 0.070;
  var
    Points: array[0..7] of TWorldPoint;

    procedure Corner(Index: Integer; Across, Along: Double);
    begin
      if AlongScreen then Points[Index] := World(X + Along, Y, Z + Across)
      else Points[Index] := World(X + Across, Y, Z + Along);
    end;

  begin
    Corner(0, -HalfWidth, -HalfLength + CAP);
    Corner(1, -HalfWidth * 0.57, -HalfLength);
    Corner(2, HalfWidth * 0.57, -HalfLength);
    Corner(3, HalfWidth, -HalfLength + CAP);
    Corner(4, HalfWidth, HalfLength - CAP);
    Corner(5, HalfWidth * 0.57, HalfLength);
    Corner(6, -HalfWidth * 0.57, HalfLength);
    Corner(7, -HalfWidth, HalfLength - CAP);
    View.Face(Points, Ink);
  end;

begin
  Fixture(CEILING - 0.032, 0.143, 0.78, View.DistantInk(Color(Palette.Trim), Z));
  Fixture(CEILING - 0.069, 0.102, 0.71, View.DistantInk(Color(Palette.Accent), Z));
end;

procedure DrawAxialTiles(const View: TDriveView; const Palette: TDrivePalette);
var
  Tile, Grout, Ink: TPIXEL_RGBA;
  Y, Col, TileRow: Integer;
  Depth, Scale, WorldZ, Seam, PixelDepth, Brightness, TileWidth, X: Double;
begin
  TileWidth := View.RoadHalf * 2 / TILE_COLUMNS;
  for Y := Max(0, Ceil(View.Horizon + View.EyeY * View.Focal / View.Distance - 0.5))
    to View.Raster.Height - 1 do
  begin
    Scale := (Y + 0.5 - View.Horizon) / View.EyeY;
    Depth := View.Focal / Scale;
    WorldZ := Depth + View.Advance;
    TileRow := Floor(WorldZ / SLICE_LENGTH);
    Seam := WorldZ - TileRow * SLICE_LENGTH;
    Seam := Min(Seam, SLICE_LENGTH - Seam);
    PixelDepth := Depth / (Y + 0.5 - View.Horizon);
    Brightness := LampLevel(WorldZ);
    Brightness := Brightness * (1 - 0.34 * Min(1, 0.026 / PixelDepth) *
      (1 - Smooth01((Seam - 0.012) / (0.55 * PixelDepth))));
    Tile := View.DistantInk(Shade(Color(Palette.Road), Brightness), Depth);
    X := View.ScreenX(-View.RoadHalf, Scale);
    for Col := 0 to TILE_COLUMNS - 1 do
    begin
      Ink := Shade(Tile, 0.965 + 0.071 * SceneNoise(View.Seed, TileRow, 601 + Col));
      View.Raster.Span(Y, X + Col * TileWidth * Scale, X + (Col + 1) * TileWidth * Scale, Ink);
    end;
    Grout := Shade(Tile, 0.69);
    Grout.A := Round(Grout.A * 0.74);
    for Col := 1 to TILE_COLUMNS - 1 do
      View.Raster.Span(Y, X + (Col * TileWidth - 0.008) * Scale,
        X + (Col * TileWidth + 0.008) * Scale, Grout);
  end;
end;

procedure DrawAxialSlice(const View: TDriveView; const Palette: TDrivePalette; const Arch: TArch;
  StartZ, EndZ, Level: Double);
var
  Steel, Tile, Seam, Ink: TPIXEL_RGBA;
  RimZ, LightDepth, SideX, Y: Double;
  I, Side: Integer;
begin
  LightDepth := (StartZ + EndZ) * 0.5;
  RimZ := Min(EndZ, StartZ + 0.062);
  Steel := View.DistantInk(Shade(Color(Palette.Structure), Level), LightDepth);
  for I := 0 to ARCH_PANELS - 1 do
  begin
    Ink := Shade(Steel, (Arch[I].Metal + Arch[I + 1].Metal) * 0.5);
    View.Face([World(Arch[I].X, Arch[I].Y, StartZ), World(Arch[I].X, Arch[I].Y, EndZ),
      World(Arch[I + 1].X, Arch[I + 1].Y, EndZ), World(Arch[I + 1].X, Arch[I + 1].Y, StartZ)], Ink);
    View.Face([World(Arch[I].X, Arch[I].Y, StartZ), World(Arch[I].X, Arch[I].Y, RimZ),
      World(Arch[I + 1].X, Arch[I + 1].Y, RimZ), World(Arch[I + 1].X, Arch[I + 1].Y, StartZ)],
      Shade(Ink, 0.72));
  end;

  Tile := View.DistantInk(Shade(Color(Palette.Shoulder), Level), LightDepth);
  Seam := Shade(Tile, 0.77);
  for Side := 0 to 1 do
  begin
    SideX := (Side * 2 - 1) * View.RoadHalf;
    View.Side(SideX, 0, TILE_WALL, StartZ, EndZ, Shade(Tile, 0.95 + Side * 0.07));
    View.Side(SideX, 0, 0.041, StartZ, EndZ, Shade(Tile, 0.62));
    View.Side(SideX, TILE_WALL - 0.037, TILE_WALL, StartZ, EndZ, Shade(Tile, 1.07));
    for I := 0 to 3 do
    begin
      Y := I * TILE_WALL / 4;
      if I > 0 then View.Side(SideX, Y, Y + 0.011, StartZ, EndZ, Seam);
      RimZ := StartZ + (I and 1) * SLICE_LENGTH * 0.5;
      if RimZ < EndZ then
        View.Side(SideX, Y, Y + TILE_WALL / 4, RimZ, Min(EndZ, RimZ + 0.011), Seam);
    end;
  end;
end;

procedure DrawPedestrianTunnel(const View: TDriveView; const Palette: TDrivePalette; Background: Boolean);
var
  Arch: TArch;
  First, Last, I: Integer;
  StartZ, EndZ: Double;
begin
  if Background then DrawBackdrop(View, wpPedestrianTunnel, Palette);
  MakeArch(View.RoadHalf, Arch);
  DrawAxialTiles(View, Palette);
  First := Floor((View.Advance + DRIVE_NEAR) / SLICE_LENGTH);
  Last := Ceil((View.Advance + View.Distance) / SLICE_LENGTH) - 1;
  for I := Last downto First do
  begin
    StartZ := I * SLICE_LENGTH - View.Advance;
    EndZ := Min(View.Distance, StartZ + SLICE_LENGTH);
    DrawAxialSlice(View, Palette, Arch, StartZ, EndZ, LampLevel((I + 0.5) * SLICE_LENGTH));
  end;
  First := Floor((View.Advance + DRIVE_NEAR - LAMP_CENTER) / DRIVE_CELL);
  Last := Floor((View.Advance + View.Distance - LAMP_CENTER) / DRIVE_CELL);
  for I := Last downto First do
  begin
    StartZ := I * DRIVE_CELL + LAMP_CENTER - View.Advance;
    if StartZ + 0.78 > DRIVE_NEAR then DrawLamp(View, Palette, 0, StartZ, False);
  end;
end;

procedure FillSideBase(const View: TDriveView; const Palette: TDrivePalette; WallZ: Double);
var
  Steel, Tile, Floor, Ink: TPIXEL_RGBA;
  WallY: Double;
  Y: Integer;
begin
  Steel := Shade(Color(Palette.Structure), 0.92);
  Tile := Shade(Color(Palette.Shoulder), 0.92);
  Floor := Shade(Color(Palette.Road), 0.92);
  for Y := 0 to View.Raster.Height - 1 do
  begin
    WallY := View.EyeY - (Y + 0.5 - View.Horizon) * WallZ / View.Focal;
    if WallY > TILE_WALL then Ink := Steel
    else if WallY > 0 then Ink := Tile
    else Ink := Floor;
    View.Raster.Span(Y, 0, View.Raster.Width, Ink);
  end;
end;

procedure DrawSideSlice(const View: TDriveView; const Palette: TDrivePalette; const Arch: TArch;
  LeftX, RightX, AxisZ, Level: Double);
var
  Steel, Tile, Grout, Floor, Ink: TPIXEL_RGBA;
  P, Q: TArchPoint;
  I: Integer;
  WallZ, Depth, Y: Double;
begin
  Steel := Shade(Color(Palette.Structure), Level);
  Tile := Shade(Color(Palette.Shoulder), Level);
  Floor := Shade(Color(Palette.Road), Level);
  WallZ := AxisZ + View.RoadHalf;
  View.Ground(LeftX, RightX, DRIVE_NEAR, WallZ, Floor);
  Grout := Shade(Floor, 0.68);
  View.Ground(LeftX, LeftX + 0.016, DRIVE_NEAR, WallZ, Grout);
  for I := 1 to TILE_COLUMNS - 1 do
  begin
    Depth := WallZ * I / TILE_COLUMNS;
    View.Ground(LeftX, RightX, Depth, Depth + 0.018, Grout);
  end;
  View.Front(LeftX, RightX, 0, TILE_WALL, WallZ, Tile);
  Grout := Shade(Tile, 0.77);
  for I := 1 to 3 do
  begin
    Y := I * TILE_WALL / 4;
    View.Front(LeftX, RightX, Y, Y + 0.011, WallZ, Grout);
  end;
  View.Front(LeftX, LeftX + 0.013, 0, TILE_WALL, WallZ, Grout);
  View.Front(LeftX, RightX, TILE_WALL - 0.037, TILE_WALL, WallZ, Shade(Tile, 1.07));
  View.Ground(LeftX, RightX, DRIVE_NEAR, AxisZ, Shade(Steel, 1.02), CEILING);
  View.Ground(LeftX, LeftX + 0.061, DRIVE_NEAR, AxisZ, Shade(Steel, 0.74), CEILING);

  for I := 0 to ARCH_PANELS div 2 - 1 do
  begin
    P := Arch[I];
    Q := Arch[I + 1];
    Ink := Shade(Steel, (P.Metal + Q.Metal) * 0.5);
    View.Face([World(LeftX, P.Y, AxisZ + P.X), World(RightX, P.Y, AxisZ + P.X),
      World(RightX, Q.Y, AxisZ + Q.X), World(LeftX, Q.Y, AxisZ + Q.X)], Ink);
    View.Face([World(LeftX, P.Y, AxisZ + P.X), World(LeftX + 0.061, P.Y, AxisZ + P.X),
      World(LeftX + 0.061, Q.Y, AxisZ + Q.X), World(LeftX, Q.Y, AxisZ + Q.X)], Shade(Ink, 0.75));
  end;
end;

procedure DrawPedestrianTunnelSide(const View: TDriveView; const Palette: TDrivePalette; Travel: Double);
var
  Arch: TArch;
  Strip: TDriveStrip;
  AxisZ, X, LeftX: Double;
  I, Slice: Integer;
begin
  AxisZ := 2.45 + View.RoadHalf * 0.08;
  MakeArch(View.RoadHalf, Arch);
  FillSideBase(View, Palette, AxisZ + View.RoadHalf);
  Strip := VisibleStrip(View, Travel, AxisZ + View.RoadHalf, DRIVE_CELL);
  for I := Strip.First to Strip.Last do
  begin
    X := Strip.X(I);
    for Slice := 0 to BAY_SLICES - 1 do
    begin
      LeftX := X + Slice * SLICE_LENGTH;
      DrawSideSlice(View, Palette, Arch, LeftX, LeftX + SLICE_LENGTH, AxisZ,
        LampLevel((Slice + 0.5) * SLICE_LENGTH));
    end;
  end;
  for I := Strip.First to Strip.Last do
    DrawLamp(View, Palette, Strip.X(I) + LAMP_CENTER, AxisZ + 0.25, True);
end;

end.
