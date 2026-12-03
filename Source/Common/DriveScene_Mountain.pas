unit DriveScene_Mountain;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 土の山道、両側の斜面と広葉樹、地面に落ちる木漏れ日を描く。

interface

uses DriveScene_Geometry, DriveScene_Landscape, DriveScene_Settings;

// 縦方向の 1 区間と、横から見た山道の可視範囲をそれぞれ描画する。
procedure DrawMountainCell(const View: TDriveView; const Settings: TDriveSettings;
  const Palette: TDrivePalette; Index: Integer; Z0: Double);
procedure DrawMountainSide(const View: TDriveView; const Settings: TDriveSettings;
  const Palette: TDrivePalette; PathEnd, Travel: Double);

implementation

uses System.Math, AviUtl2FilterTypes, DriveScene_Raster;

const
  SIDES: array[0..1] of Integer = (-1, 1);
  SOIL_BANDS: array[0..4] of Double = (0.0, 0.45, 1.15, 2.15, 4.05);

procedure MountainTree(const View: TDriveView; X, Y, Z, Form, LeafTone, Bend: Double);
var
  Bark, Light, Leaf: TPIXEL_RGBA;
  Height, Width, AtX, AtY, Spread, LobeX, LobeY, W: Double;
  Lobe: Integer;
begin
  Height := 2.65 + 2.45 * Form;
  Width := 0.059 + 0.10 * LeafTone;
  AtX := X + Bend;
  AtY := Y + Height;
  Bark := View.DistantInk(Tint(Color($615345), Color($8B805D), LeafTone * 0.72), Z);
  Light := Shade(Bark, 1.19);
  View.Face([World(X - Width * 1.24, Y, Z), World(X + Width, Y, Z),
    World(AtX + Width * 0.32, AtY, Z), World(AtX - Width * 0.35, AtY, Z)], Bark);
  View.Face([World(X - Width * 0.92, Y, Z), World(X - Width * 0.35, Y, Z),
    World(AtX - Width * 0.07, AtY, Z), World(AtX - Width * 0.30, AtY, Z)], Light);
  View.Face([World(X + Bend * 0.46 - Width * 0.41, Y + Height * 0.48, Z),
    World(AtX - 0.81, AtY - 0.32, Z), World(AtX - 0.69, AtY - 0.38, Z),
    World(X + Bend * 0.51, Y + Height * 0.58, Z)], Bark);
  View.Face([World(X + Bend * 0.63, Y + Height * 0.60, Z),
    World(AtX + 0.95, AtY + 0.09, Z), World(AtX + 0.81, AtY - 0.07, Z),
    World(X + Bend * 0.61 + Width * 0.32, Y + Height * 0.53, Z)], Light);

  Spread := 1.38 + 0.83 * LeafTone;
  for Lobe := 0 to 4 do
  begin
    LobeX := AtX + Spread * (Lobe - 2) * 0.51;
    LobeY := AtY + (2 - Abs(Lobe - 2)) * 0.27 - 0.39 * Ord(Odd(Lobe));
    W := Spread * (0.44 + (Lobe mod 3) * 0.064);
    Leaf := Tint(Color($456C34), Color($B5C95A), 0.27 + 0.45 * LeafTone + Lobe * 0.061);
    Leaf := View.DistantInk(Leaf, Z);
    View.Face([World(LobeX - W, LobeY, Z), World(LobeX - W * 0.75, LobeY + W * 0.56, Z),
      World(LobeX + W * 0.12, LobeY + W * 0.78, Z), World(LobeX + W, LobeY + W * 0.24, Z),
      World(LobeX + W * 0.79, LobeY - W * 0.47, Z), World(LobeX - W * 0.22, LobeY - W * 0.51, Z)],
      Shade(Leaf, 0.86));
    View.Face([World(LobeX - W * 0.86, LobeY + W * 0.16, Z),
      World(LobeX - W * 0.49, LobeY + W * 0.62, Z), World(LobeX + W * 0.11, LobeY + W * 0.74, Z),
      World(LobeX + W * 0.72, LobeY + W * 0.22, Z), World(LobeX + W * 0.13, LobeY - W * 0.23, Z)],
      Leaf);
    if Odd(Lobe) then
      View.Face([World(LobeX - W * 0.14, LobeY + W * 0.49, Z),
        World(LobeX + W * 0.18, LobeY + W * 0.66, Z),
        World(LobeX + W * 0.48, LobeY + W * 0.36, Z),
        World(LobeX + W * 0.11, LobeY + W * 0.24, Z)], Shade(Leaf, 1.15));
  end;
end;

function HillHeight(Seed, Index, Side: Integer): Double;
begin
  Result := (0.37 + SceneNoise(Seed, Index, 678 + Side) * 0.27) * (1.06 - Side * 0.41);
end;

function BankElevation(Gradient, Offset: Double): Double;
begin
  Result := Gradient * Offset / (1 + Offset * 0.14);
end;

procedure SunPatch(const View: TDriveView; X, Z, Size, Strength: Double);
var
  Ink: TPIXEL_RGBA;
begin
  Ink := View.DistantInk(Color($E8D9A4), Z, Strength);
  View.Face([World(X - Size, 0, Z + 0.10), World(X - Size * 0.16, 0, Z - Size * 0.57),
    World(X + Size * 0.90, 0, Z - Size * 0.18), World(X + Size, 0, Z + Size * 0.24),
    World(X + Size * 0.28, 0, Z + Size * 0.87), World(X - Size * 0.69, 0, Z + Size * 0.62)], Ink);
end;

procedure DrawMountainCell(const View: TDriveView; const Settings: TDriveSettings;
  const Palette: TDrivePalette; Index: Integer; Z0: Double);
var
  Side, Band, Slot, Channel: Integer;
  Z1, X0, X1, NearHill, FarHill, X, Y, Z, Form, Tone, Local, Density, Size: Double;
  Ink, Soil: TPIXEL_RGBA;
begin
  Z1 := Min(View.Distance, Z0 + DRIVE_CELL);
  if Z1 <= DRIVE_NEAR then Exit;
  Soil := Color(Palette.Land);
  Density := Settings.Density * 0.01;
  for Side in SIDES do
  begin
    NearHill := HillHeight(View.Seed, Index, Side);
    FarHill := HillHeight(View.Seed, Index + 1, Side);
    for Band := 0 to High(SOIL_BANDS) - 1 do
    begin
      X0 := SOIL_BANDS[Band];
      X1 := SOIL_BANDS[Band + 1];
      Ink := View.DistantInk(Shade(Soil, 0.92 + SceneNoise(View.Seed, Index, 700 + Band + Side) * 0.14),
        (Z0 + Z1) * 0.5);
      View.Face([World(Side * (View.RoadHalf + X0), BankElevation(NearHill, X0), Z0),
        World(Side * (View.RoadHalf + X0), BankElevation(FarHill, X0), Z1),
        World(Side * (View.RoadHalf + X1), BankElevation(FarHill, X1), Z1),
        World(Side * (View.RoadHalf + X1), BankElevation(NearHill, X1), Z0)], Ink);
    end;

    for Slot := 0 to 11 do
    begin
      Channel := 740 + Slot * 5 + (Side + 1) * 15;
      Local := SceneNoise(View.Seed, Index, Channel);
      Z := Z0 + 0.39 + Local * (Z1 - Z0 - 0.5);
      Size := 0.095 + SceneNoise(View.Seed, Index, Channel + 1) * 0.19;
      X := Side * (View.RoadHalf + 0.11 + (Slot mod 4) * (0.18 + Size));
      Y := BankElevation(NearHill + (FarHill - NearHill) * Local, Abs(X) - View.RoadHalf);
      Ink := View.DistantInk(Tint(Color($665F49), Color($A9A083), Local), Z);
      View.Face([World(X - Size * 0.63, Y - 0.05, Z), World(X + Size * 0.67, Y - 0.05, Z),
        World(X + Size * 0.41, Y + Size * 0.47, Z),
        World(X - Size * 0.36, Y + Size * 0.54, Z)], Ink);
    end;

    for Slot := 3 downto 0 do
    begin
      Channel := 800 + (Side + 1) * 30 + Slot * 5;
      Form := SceneNoise(View.Seed, Index, Channel);
      if Form >= Min(1, Density * (1.37 - 0.21 * Slot)) then Continue;
      Tone := SceneNoise(View.Seed, Index, Channel + 1);
      Local := 0.12 + SceneNoise(View.Seed, Index, Channel + 2) * 0.76;
      Z := Z0 + (Z1 - Z0) * Local;
      if Z < DRIVE_NEAR then Continue;
      X := 0.26 + Slot * 0.86 + Tone * 0.70;
      Y := BankElevation(NearHill + (FarHill - NearHill) * Local, X);
      X := Side * (View.RoadHalf + X);
      if Abs(View.Lateral(X, Z)) > Z * View.CenterX / View.Focal + 3.4 then Continue;
      MountainTree(View, X, Y, Z, SceneNoise(View.Seed, Index, Channel + 3), Tone,
        -Side * (0.12 + SceneNoise(View.Seed, Index, Channel + 4) * 0.72));
    end;
  end;

  for Slot := 0 to 4 do
  begin
    Form := SceneNoise(View.Seed, Index, 891 + Slot * 3);
    X := View.RoadHalf * (Form * 1.68 - 0.84);
    Z := Z0 + 0.42 + (Z1 - Z0 - 0.64) * SceneNoise(View.Seed, Index, 892 + Slot * 3);
    Size := Min(View.RoadHalf - Abs(X), 0.15 + SceneNoise(View.Seed, Index, 893 + Slot * 3) * 0.57);
    SunPatch(View, X, Z, Size, 0.16 + Form * 0.27);
  end;
end;

procedure DrawMountainSide(const View: TDriveView; const Settings: TDriveSettings;
  const Palette: TDrivePalette; PathEnd, Travel: Double);
var
  Strip: TDriveStrip;
  Row, I, Channel: Integer;
  X, Z0, Z1, Height0, Height1, FarLeft, FarRight, NearLeft, NearRight, Density, Chance, Tone: Double;
  Soil: TPIXEL_RGBA;

  function Ridge(Cell, DepthRow: Integer): Double;
  begin
    Result := DepthRow * 0.62;
    if DepthRow > 0 then Result := Result + SceneNoise(View.Seed, Cell, 962 + DepthRow) * 0.19;
  end;

begin
  Density := Settings.Density * 0.01;
  for Row := 2 downto 0 do
  begin
    Z0 := PathEnd + Row * 2.65;
    Z1 := Z0 + 2.65;
    if Z0 >= View.Distance then Continue;
    Strip := VisibleStrip(View, Travel, Z1, 2.5);
    for I := Strip.First to Strip.Last do
    begin
      Channel := 920 + Row * 4;
      X := Strip.X(I);
      Tone := SceneNoise(View.Seed, I, Channel);
      NearLeft := Ridge(I, Row);
      NearRight := Ridge(I + 1, Row);
      FarLeft := Ridge(I, Row + 1);
      FarRight := Ridge(I + 1, Row + 1);
      Height0 := (NearLeft + NearRight) * 0.5;
      Height1 := (FarLeft + FarRight) * 0.5;
      Soil := View.DistantInk(Shade(Color(Palette.Land), 0.94 + Tone * 0.12), (Z0 + Z1) * 0.5);
      View.Face([World(X - 0.012, NearLeft, Z0), World(X + 2.512, NearRight, Z0),
        World(X + 2.512, FarRight, Z1), World(X - 0.012, FarLeft, Z1)], Soil);
      Chance := SceneNoise(View.Seed, I, Channel + 1);
      if Chance < Min(1, Density * (1.37 - Row * 0.12)) then
        MountainTree(View, X + 0.28 + Tone * 1.75, Height0 + (Height1 - Height0) * 0.39, Z0 + 1.03,
          SceneNoise(View.Seed, I, Channel + 2), Tone, (Chance - 0.46) * 0.81);
    end;
  end;
  Strip := VisibleStrip(View, Travel, PathEnd, 1.25);
  for I := Strip.First to Strip.Last do
  begin
    Tone := SceneNoise(View.Seed, I, 940);
    Z0 := 1.42 + (PathEnd - 1.92) * SceneNoise(View.Seed, I, 941);
    SunPatch(View, Strip.X(I) + Tone * 0.7, Z0, 0.22 + Tone * 0.50, 0.18 + Tone * 0.23);
  end;
end;

end.
