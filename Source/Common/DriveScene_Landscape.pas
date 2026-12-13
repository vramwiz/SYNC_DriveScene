unit DriveScene_Landscape;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 景観ごとの配色と配置。建物、森林、廊下などの簡略形状を奥行き順に描く。

interface

uses AviUtl2FilterTypes, DriveScene_Settings, DriveScene_Geometry;

type
  TDrivePalette = record
    Sky, Horizon, Land, Shoulder, Road, Accent, Structure, Trim: Cardinal;
    HalfWidth, SidewalkWidth: Double;
  end;

const
  SCHOOL_GLASS = $DAE9ED;
  SCHOOL_FRAME = $9B9DA3;
  SCHOOL_DOOR = $EBE3CD;
  TUNNEL_PANEL_BOTTOM = 1.01;
  TUNNEL_PANEL_TOP = 1.69;
  TUNNEL_PANEL_INDICATOR = $64C6CF;
  DRIVE_PALETTES: array[TDrivePreset] of TDrivePalette = (
    (Sky:$79BCF0; Horizon:$D8EAF5; Land:$7D8B50; Shoulder:$C5C0B6; Road:$777572;
      Accent:$F1F0E8; Structure:$5D7548; Trim:$D9DBD6; HalfWidth:3.10; SidewalkWidth:1.80),
    (Sky:$5EAAF0; Horizon:$D7E8F8; Land:$819760; Shoulder:$CBC6BC; Road:$737983;
      Accent:$F2F0EA; Structure:$E8E3D8; Trim:$3E5065; HalfWidth:2.65; SidewalkWidth:1.75),
    (Sky:$7DB8ED; Horizon:$E3EDF5; Land:$AAA7A2; Shoulder:$B8AEA2; Road:$6D7480;
      Accent:$F1F2EF; Structure:$CAD0D4; Trim:$554C4B; HalfWidth:2.90; SidewalkWidth:2.20),
    (Sky:$89A7BC; Horizon:$D4DFE0; Land:$8B979B; Shoulder:$B3B8B6; Road:$5F6972;
      Accent:$DFE1D3; Structure:$8B9FA9; Trim:$4A6170; HalfWidth:3.80; SidewalkWidth:2.10),
    (Sky:$99B5C1; Horizon:$E1DFC7; Land:$9C9F64; Shoulder:$B1A686; Road:$9D907C;
      Accent:$C6B89A; Structure:$71834F; Trim:$847660; HalfWidth:1.85; SidewalkWidth:0),
    (Sky:$A7BE9E; Horizon:$D0D4A1; Land:$736448; Shoulder:$877956; Road:$A18F68;
      Accent:$E1D1A0; Structure:$658745; Trim:$665B3E; HalfWidth:1.16; SidewalkWidth:0),
    (Sky:$F3F2EE; Horizon:$F0EEE0; Land:$E8DFCA; Shoulder:$C5966E; Road:$EEE7D6;
      Accent:$FFFDF2; Structure:$DFE0CF; Trim:$5F5247; HalfWidth:1.70; SidewalkWidth:0),
    (Sky:$25292C; Horizon:$41484A; Land:$555652; Shoulder:$9B927B; Road:$41494D;
      Accent:$E5DDB8; Structure:$575650; Trim:$34393C; HalfWidth:2.50; SidewalkWidth:0),
    (Sky:$525753; Horizon:$777970; Land:$686963; Shoulder:$C4BFAD; Road:$A39D8D;
      Accent:$FCF9EC; Structure:$898D89; Trim:$555954; HalfWidth:1.40; SidewalkWidth:0),
    (Sky:$A1B6C8; Horizon:$D7DFDA; Land:$819B65; Shoulder:$A3A47F; Road:$C1BBA5;
      Accent:$E3DAC5; Structure:$607E50; Trim:$848B65; HalfWidth:1.28; SidewalkWidth:0));

// 学校の廊下と両種のトンネルを屋内景観として判定する。
function IsInterior(Preset: TDrivePreset): Boolean;
// 屋外の空、霞、地物の色と建物の点灯状態を 0～24 時の指定から求める。
procedure SetOutdoorLight(var View: TDriveView; Hour: Double);
// 車用トンネルの灯具の発光色。Row は照明列の位相。
function TunnelLampColor(Index, Row: Integer): Cardinal;
// 空と固定遠景を描く。背景なしの場合は呼び出さない。
procedure DrawBackdrop(const View: TDriveView; Preset: TDrivePreset; const Palette: TDrivePalette);
// 地面は画面の行から Z を逆算し、道・縁・路側の境界を同じ消失点へ投影する。
procedure DrawGround(const View: TDriveView; Preset: TDrivePreset; const Palette: TDrivePalette);
// Z0 から 1 区間分の模様と構造物を描く。呼出側で遠い区間から順に処理する。
procedure DrawLandscapeCell(const View: TDriveView; const Settings: TDriveSettings;
  const Palette: TDrivePalette; Index: Integer; Z0: Double);
// 同じ景観の形状を正面構図と横向き構図で使う。X と Z は投影前の座標。
procedure DrawTree(const View: TDriveView; X, Z, Height, Width, Variety: Double;
  const Palette: TDrivePalette; UseRoadColors: Boolean = False);
// 住宅・店舗・ビルの面と窓を描く。Variant は 0 以上 1 未満の配置用の値。
procedure DrawBuilding(const View: TDriveView; Preset: TDrivePreset; const Palette: TDrivePalette;
  X, Z, Variant: Double);

implementation

uses System.Math, DriveScene_Raster;

const
  SIDES: array[0..1] of Integer = (-1, 1);
  HOUSE_WALLS: array[0..4] of Cardinal = ($E9DBCA, $F2EEE3, $E8EBEC, $E7DED1, $F0EEE9);
  HOUSE_ROOFS: array[0..4] of Cardinal = ($705347, $354863, $65524B, $3A4D65, $435262);
  OFFICE_WALLS: array[0..4] of Cardinal = ($8297A7, $9EAAA9, $A2A295, $9293A1, $A7ADA3);
  SHOP_AWNINGS: array[0..4] of Cardinal = ($244F78, $BC273B, $B68536, $1C625A, $743E4E);
  SHOP_WALLS: array[0..4] of Cardinal = ($D6E1E7, $AD7F6E, $DAC8A2, $DDE2E2, $BDB7AC);

function IsInterior(Preset: TDrivePreset): Boolean;
begin
  Result := Preset in [wpSchool, wpTunnel, wpPedestrianTunnel];
end;

procedure SetOutdoorLight(var View: TDriveView; Hour: Double);
const
  TWILIGHT_SKY: array[Boolean] of Cardinal = ($7D89B4, $635687);
  TWILIGHT_HORIZON: array[Boolean] of Cardinal = ($F4BC91, $F29C71);
var
  HoursFromMidnight, Daylight, Twilight: Double;
  Evening: Boolean;
begin
  View.BuildingLights := (Hour >= 18) and (Hour <= 23);
  // 0 時と 24 時は同じ夜景。4～8 時と 16～20 時は夜と昼を滑らかにつなぐ。
  HoursFromMidnight := Min(Hour, DRIVE_HOURS_PER_DAY - Hour);
  Daylight := Smooth01((HoursFromMidnight - 4) / 4);
  if Daylight = 1 then Exit;
  Twilight := 0.85 * Smooth01(1 - Abs(HoursFromMidnight - 6) / 2);
  Evening := Hour > DRIVE_HOURS_PER_DAY / 2;
  View.SkyColor := Tint(Tint(Color($101D39), View.SkyColor, Daylight),
    Color(TWILIGHT_SKY[Evening]), Twilight);
  View.FogColor := Tint(Tint(Color($283B59), View.FogColor, Daylight),
    Color(TWILIGHT_HORIZON[Evening]), Twilight);
  View.AmbientLight := Tint(Tint(Color($3D4F74), Color($FFFFFF), Daylight),
    Color($B88E84), Twilight);
end;

function TunnelLampColor(Index, Row: Integer): Cardinal;
begin
  if ((Index + Row) and 3) = 1 then Result := $FFE0A9
  else Result := $E3F5FF;
end;

procedure DrawBackdrop(const View: TDriveView; Preset: TDrivePreset; const Palette: TDrivePalette);
var
  Ink: TPIXEL_RGBA;
  Y, I, Layer, Count: Integer;
  X0, X1, Peak, Baseline, Step, Altitude: Double;
begin
  for Y := 0 to View.Raster.Height - 1 do
  begin
    Ink := Tint(View.SkyColor, View.FogColor, Smooth01((Y + 0.5) / Max(1, View.Horizon)));
    View.Raster.Span(Y, 0, View.Raster.Width, Ink);
  end;
  if IsInterior(Preset) then Exit;
  Baseline := View.Horizon + View.Raster.Height * 0.047;
  for Layer := 0 to 1 do
  begin
    Ink := Tint(View.FogColor, View.AmbientInk(Color(Palette.Structure)), 0.30 + Layer * 0.12);
    if Preset in [wpResidential, wpShopping, wpOffice] then Count := 22 + Layer * 9
    else Count := 8 + Layer * 6;
    Step := View.Raster.Width / Count;
    for I := -1 to Count do
    begin
      X0 := Step * (I + Layer * 0.43);
      X1 := X0 + Step * 1.13;
      Peak := SceneNoise(View.Seed, I, Layer + 1);
      Altitude := View.Raster.Height * (0.037 + Peak * 0.077) * (1 - 0.21 * Layer);
      if Preset in [wpResidential, wpShopping, wpOffice] then
        View.Raster.Polygon([Point2(X0, Baseline), Point2(X0, Baseline - Altitude),
          Point2(X1, Baseline - Altitude), Point2(X1, Baseline)], Ink)
      else
        View.Raster.Polygon([Point2(X0 - Step * 0.48, Baseline),
          Point2(X0 + Step * 0.33, Baseline - Altitude),
          Point2(X1 + Step * 0.61, Baseline)], Ink);
    end;
  end;
end;

procedure DrawGround(const View: TDriveView; Preset: TDrivePreset; const Palette: TDrivePalette);
var
  Road, Land, Shoulder: TPIXEL_RGBA;
  RoadInk, LandInk, LeftInk, RightInk: TPIXEL_RGBA;
  Y, CellIndex, SlabIndex: Integer;
  Z, Scale, Outer, LeftX, RightX, OuterLeft, OuterRight, CellPosition: Double;
  Interior, HasSidewalk: Boolean;
begin
  Road := Color(Palette.Road);
  Land := Color(Palette.Land);
  Shoulder := Color(Palette.Shoulder);
  Interior := IsInterior(Preset);
  HasSidewalk := View.SidewalkWidth > 0;
  if HasSidewalk then Outer := View.RoadHalf + View.SidewalkWidth
  else if Interior then Outer := View.RoadHalf + 0.09
  else Outer := View.RoadHalf + 0.38;
  for Y := Max(0, Ceil(View.Horizon + View.EyeY * View.Focal / View.Distance - 0.5))
    to View.Raster.Height - 1 do
  begin
    Scale := (Y + 0.5 - View.Horizon) / View.EyeY;
    Z := View.Focal / Scale;
    LeftX := View.ScreenX(-View.RoadHalf, Scale);
    RightX := View.ScreenX(View.RoadHalf, Scale);
    OuterLeft := View.ScreenX(-Outer, Scale);
    OuterRight := View.ScreenX(Outer, Scale);
    RoadInk := View.DistantInk(Shade(Road, 0.91 + 0.11 * Smooth01(Z / 18)), Z);
    LandInk := View.DistantInk(Land, Z);
    if HasSidewalk then
    begin
      // 路面と同じ行塗りの中で舗装の色を選び、歩道全体への再合成を省く。
      CellPosition := (View.Advance + Z) / DRIVE_CELL;
      CellIndex := Floor(CellPosition);
      SlabIndex := Trunc((CellPosition - CellIndex) * 4);
      LeftInk := View.DistantInk(Shade(Shoulder,
        0.95 + 0.10 * SceneNoise(View.Seed, CellIndex, 85 + SlabIndex)), Z);
      RightInk := View.DistantInk(Shade(Shoulder,
        0.95 + 0.10 * SceneNoise(View.Seed, CellIndex, 93 + SlabIndex)), Z);
    end
    else
    begin
      LeftInk := View.DistantInk(Shoulder, Z);
      RightInk := LeftInk;
    end;
    if not Interior then
    begin
      View.Raster.Span(Y, 0, OuterLeft, LandInk);
      View.Raster.Span(Y, OuterRight, View.Raster.Width, LandInk);
    end;
    View.Raster.Span(Y, OuterLeft, LeftX, LeftInk);
    View.Raster.Span(Y, LeftX, RightX, RoadInk);
    View.Raster.Span(Y, RightX, OuterRight, RightInk);
  end;
end;

procedure DrawSidewalk(const View: TDriveView; const Palette: TDrivePalette; Z0: Double);
var
  Pavement, Ink: TPIXEL_RGBA;
  Side, Slab: Integer;
  Inner, Outer, X, Z, Joint: Double;
begin
  Pavement := Color(Palette.Shoulder);
  for Side in SIDES do
  begin
    Inner := Side * View.RoadHalf;
    Outer := Inner + Side * View.SidewalkWidth;
    Ink := View.DistantInk(Shade(Pavement, 1.21), Z0 + DRIVE_CELL * 0.5);
    View.Ground(Inner, Inner + Side * 0.13, Z0, Z0 + DRIVE_CELL, Ink);
    Ink := View.DistantInk(Shade(Pavement, 0.78), Z0 + DRIVE_CELL * 0.5, 0.62);
    View.Ground(Outer - Side * 0.06, Outer, Z0, Z0 + DRIVE_CELL, Ink);
    for Slab := 0 to 3 do
    begin
      Z := Z0 + Slab * (DRIVE_CELL / 4);
      Ink := View.DistantInk(Shade(Pavement, 0.78), Z, 0.73);
      View.Ground(Inner + Side * 0.13, Outer - Side * 0.06, Z, Z + 0.026, Ink);
      Joint := 0.33 + (Slab and 1) * 0.32;
      X := Inner + Side * View.SidewalkWidth * Joint;
      View.Ground(X - 0.011, X + 0.011, Z + 0.026, Z + DRIVE_CELL / 4, Ink);
    end;
  end;
end;

procedure DrawGroundDetails(const View: TDriveView; Preset: TDrivePreset;
  const Palette: TDrivePalette; Index: Integer; Z0: Double);
var
  Ink, Surface: TPIXEL_RGBA;
  X, Z, Size, Rail, Opacity: Double;
  I, Side, TileSeed: Integer;
begin
  Z := Z0 + 0.28;
  Ink := View.DistantInk(Color(Palette.Accent), Z);
  Surface := Color(Palette.Road);
  if not View.Route.Enabled and (Preset in [wpRoad, wpOffice]) then
  begin
    View.Ground(-0.046, 0.046, Z, Z + 1.73, Ink);
    for Side in SIDES do
    begin
      Rail := Side * (View.RoadHalf - 0.15);
      View.Ground(Rail - 0.036, Rail + 0.036, Z0, Z0 + DRIVE_CELL,
        View.DistantInk(Color(Palette.Accent), Z, 0.74));
    end;
  end;
  if View.SidewalkWidth > 0 then DrawSidewalk(View, Palette, Z0);
  for I := -Ceil(View.RoadHalf / 1.15) - 1 to Ceil(View.RoadHalf / 1.15) + 1 do
  begin
    TileSeed := View.Seed xor (I and (DRIVE_REPEAT_CELLS - 1));
    X := (I + SceneNoise(TileSeed, Index, 23) * 0.58) * 1.15;
    Z := Z0 + 0.8 + 3.55 * SceneNoise(TileSeed, Index, 41);
    Size := 0.14 + 0.27 * SceneNoise(TileSeed, Index, 57);
    Ink := View.DistantInk(Shade(Surface, 0.80 + SceneNoise(TileSeed, Index, 71) * 0.46), Z,
      Smooth01((View.RoadHalf - Abs(X) - Size) / 0.40) * 0.61);
    View.Ground(X - Size, X + Size, Z, Z + Size * 0.24, Ink);
  end;
  if Preset = wpCountry then
    for Side in SIDES do
    begin
      for I := -1 to 3 do
      begin
        X := View.RoadHalf + 0.86 + I * 0.69;
        Z := Z0 + 0.15;
        Opacity := Smooth01((X - View.RoadHalf - 0.45) / 0.41) *
          Smooth01((View.RoadHalf + 3.03 - X) / 0.50);
        Ink := View.DistantInk(Shade(Color(Palette.Land), 0.89), Z, 0.76 * Opacity);
        View.Ground(Min(Side * X, Side * (X + 0.24)), Max(Side * X, Side * (X + 0.24)),
          Z, Z + 3.44, Ink);
      end;
    end;
end;

procedure DrawTree(const View: TDriveView; X, Z, Height, Width, Variety: Double;
  const Palette: TDrivePalette; UseRoadColors: Boolean);
var
  Ink, Dark: TPIXEL_RGBA;
  H, W, Reach, Tone: Double;
begin
  W := Width * 0.5;
  H := Height;
  Reach := H * 0.49;
  if UseRoadColors then Ink := View.DistantInk(Color($283740), Z, 0.29)
  else Ink := View.DistantInk(Color($343F35), Z, 0.22);
  View.Face([World(X - W * 0.27, 0, Z - 0.20), World(X + W * 0.21, 0, Z - 0.17),
    World(X + Reach + W * 0.31, 0, Z + Reach * 0.56),
    World(X + Reach + W * 0.18, 0, Z + Reach * 0.95),
    World(X + Reach - W * 0.41, 0, Z + Reach * 1.02)], Ink);
  Ink := View.DistantInk(Color($5B5242), Z);
  View.Face([World(X - W * 0.12, 0, Z), World(X + W * 0.10, 0, Z),
    World(X + W * 0.04, H * 0.70, Z), World(X - W * 0.046, H * 0.70, Z)], Ink);
  if UseRoadColors then
  begin
    // 日向と影で色相も変え、木ごとに緑の濃さに幅を持たせる。
    Tone := Smooth01(Variety * 1.16);
    Ink := View.DistantInk(Tint(Color($668A39), Color($A0B447), Tone), Z);
    Dark := View.DistantInk(Tint(Color($3D542D), Color($647335), Tone), Z);
  end
  else
  begin
    Ink := View.DistantInk(Shade(Color(Palette.Structure), 0.78 + Variety * 0.28), Z);
    Dark := Shade(Ink, 0.86);
  end;
  View.Face([World(X - W * 0.78, H * 0.52, Z), World(X - W, H * 0.67, Z),
    World(X - W * 0.70, H * 0.88, Z), World(X - W * 0.20, H, Z),
    World(X + W * 0.55, H * 0.94, Z), World(X + W, H * 0.76, Z),
    World(X + W * 0.79, H * 0.53, Z), World(X + W * 0.16, H * 0.42, Z)], Dark);
  View.Face([World(X - W * 0.82, H * 0.69, Z), World(X - W * 0.60, H * 0.9, Z),
    World(X - W * 0.13, H * 0.98, Z), World(X + W * 0.49, H * 0.89, Z),
    World(X + W * 0.67, H * 0.71, Z), World(X - W * 0.08, H * 0.57, Z)], Ink);
end;

procedure DrawPost(const View: TDriveView; X, Z: Double; const Palette: TDrivePalette;
  const Preset: TDrivePreset);
var
  Ink: TPIXEL_RGBA;
  Span: Double;
begin
  if Preset = wpCountry then
  begin
    Ink := View.DistantInk(Color(Palette.Trim), Z, 0.92);
    Span := 0.046;
    View.Front(X - Span, X + Span, 0, 0.91, Z, Ink);
    View.Side(X, 0.64, 0.74, Z, Z + DRIVE_CELL, Ink);
    View.Side(X, 0.35, 0.42, Z, Z + DRIVE_CELL, Ink);
  end
  else if Preset = wpRoad then
  begin
    Ink := View.DistantInk(Color(Palette.Trim), Z);
    View.Front(X - 0.043, X + 0.043, 0, 0.72, Z, Ink);
    Ink := View.DistantInk(Color($AA7955), Z);
    View.Front(X - 0.044, X + 0.044, 0.57, 0.68, Z - 0.001, Ink);
  end;
end;

procedure DrawBuilding(const View: TDriveView; Preset: TDrivePreset; const Palette: TDrivePalette;
  X, Z, Variant: Double);
var
  Wall, ShadeWall, Frame, Glass, Roof, Awning, Shadow, Accent, Fence: TPIXEL_RGBA;
  LitGlass, WindowInk: TPIXEL_RGBA;
  X0, X1, InnerX, H, BackZ, Pitch, Mid, Step, WX, WY, WZ: Double;
  Col, Level, Levels, Side, ColorIndex, WindowSeed: Integer;
begin
  X0 := X - 1.20 - Variant * 0.47;
  X1 := X + 1.20 + Variant * 0.47;
  BackZ := Z + 2.52;
  case Preset of
    wpOffice: H := 5.0 + 5.4 * Variant;
    wpShopping: H := 2.5 + 0.9 * Variant;
  else
    H := 2.35 + 1.15 * Variant;
  end;
  if Preset in [wpResidential, wpShopping] then
    Shadow := View.DistantInk(Color($303D53), Z, 0.30)
  else
    Shadow := View.DistantInk(Color($33383A), Z, 0.19);
  View.Face([World(X0 - 0.08, 0, Z), World(X1 + 0.09, 0, Z),
    World(X1 + H * 0.34, 0, BackZ + H * 0.34), World(X0 + H * 0.34, 0, BackZ + H * 0.34)], Shadow);
  ColorIndex := Trunc(Variant * 5);
  Frame := Shade(Color(Palette.Structure), 1.20);
  Glass := Color($607681);
  Roof := Color(Palette.Trim);
  case Preset of
    wpOffice: Wall := Tint(Color(Palette.Structure), Color(OFFICE_WALLS[ColorIndex]), 0.76);
    wpResidential:
      begin
        Wall := Color(HOUSE_WALLS[ColorIndex]);
        Roof := Color(HOUSE_ROOFS[ColorIndex]);
        Frame := Color($E2DED6);
        Glass := Color($527591);
      end;
    wpShopping:
      begin
        Wall := Color(SHOP_WALLS[ColorIndex]);
        Frame := Color($666E71);
        Glass := Color($536C79);
      end;
  else
    Wall := Tint(Color(Palette.Structure), Color($AEA190), Variant * 0.43);
  end;
  ShadeWall := Wall;
  Wall := View.DistantInk(Wall, Z);
  // 日陰側の青みも、奥の建物では遠景色になじませる。
  if Preset in [wpResidential, wpShopping] then
    ShadeWall := View.DistantInk(Tint(ShadeWall, Color($4F637F), 0.26), Z)
  else
    ShadeWall := Shade(Wall, 0.84);
  Frame := View.DistantInk(Frame, Z);
  Glass := View.DistantInk(Glass, Z);
  LitGlass := Glass;
  if View.BuildingLights then
  begin
    if Preset = wpOffice then
      LitGlass := Tint(Color($DBE8F2), Color($FFE1A6), Variant)
    else
      LitGlass := Tint(Color($FFC37B), Color($FFEDBD), Variant);
    LitGlass := View.DistantLight(LitGlass, Z);
  end;
  Roof := View.DistantInk(Roof, Z);
  Side := 0;
  InnerX := X0;
  if View.Lateral(X0, Z) > 0 then Side := 1
  else if View.Lateral(X1, Z) < 0 then
  begin
    Side := -1;
    InnerX := X1;
  end;
  if Side <> 0 then View.Side(InnerX, 0, H, Z, BackZ, ShadeWall);
  View.Front(X0, X1, 0, H, Z, Wall);
  if Preset = wpResidential then
  begin
    Mid := (X0 + X1) * 0.5;
    Pitch := 0.66 + Variant * 0.39;
    View.Face([World(X0 - 0.11, H, Z - 0.10), World(X1 + 0.11, H, Z - 0.10),
      World(Mid, H + Pitch, Z - 0.10)], Shade(Roof, 1.20));
    if Side <> 0 then
      View.Face([World(InnerX, H, Z - 0.10), World(Mid, H + Pitch, Z - 0.10),
        World(Mid, H + Pitch, BackZ + 0.15), World(InnerX, H, BackZ + 0.15)], Roof);
  end
  else
    View.Front(X0 - 0.06, X1 + 0.06, H - 0.13, H + 0.07, Z - 0.014, Roof);
  Levels := Max(1, Floor(H / 1.65));
  Step := H / Levels;
  // 建物固有の値から点灯する窓を選び、視点が動いても各窓の状態を保つ。
  WindowSeed := Trunc(Variant * 65536);
  for Level := 0 to Levels - 1 do
  begin
    WY := 0.46 + Level * Step;
    for Col := 0 to 2 do
    begin
      WX := X0 + (X1 - X0) * (0.20 + 0.30 * Col);
      WindowInk := Glass;
      if View.BuildingLights and (((Level = 0) and (Col = WindowSeed mod 3)) or
        (SceneNoise(View.Seed, WindowSeed, 480 + Level * 3 + Col) < 0.58)) then
        WindowInk := LitGlass;
      View.Front(WX - 0.31, WX + 0.31, WY - 0.065, WY + 0.64, Z - 0.012, Frame);
      View.Front(WX - 0.25, WX + 0.25, WY, WY + 0.57, Z - 0.015, WindowInk);
      View.Front(WX - 0.018, WX + 0.018, WY, WY + 0.57, Z - 0.016, Frame);
      WZ := Z + 0.48 + Col * 0.71;
      if Side <> 0 then
        View.Side(InnerX - Side * 0.008, WY, WY + 0.52, WZ, WZ + 0.39, Shade(WindowInk, 0.9));
    end;
  end;
  if Preset = wpShopping then
  begin
    Awning := View.DistantInk(Color(SHOP_AWNINGS[ColorIndex]), Z);
    Accent := View.DistantInk(Color($E4DFD6), Z);
    View.Front(X0 + 0.22, X1 - 0.22, 0.18, 1.14, Z - 0.018, LitGlass);
    View.Front(X0 + 0.18, X1 - 0.18, 1.40, 1.72, Z - 0.022, Accent);
    View.Front(X0 + 0.34, X1 - 0.34, 1.46, 1.61, Z - 0.024, Awning);
    if Side <> 0 then
    begin
      View.Side(InnerX - Side * 0.012, 1.38, 1.68, Z + 0.23, BackZ - 0.24, Accent);
      View.Side(InnerX - Side * 0.016, 1.43, 1.62, Z + 0.37, BackZ - 0.38, Awning);
    end;
    for Col := 0 to 7 do
    begin
      Step := (X1 - X0) / 8;
      WX := X0 + Col * Step;
      View.Face([World(WX, 1.21, Z - 0.44), World(WX + Step, 1.21, Z - 0.44),
        World(WX + Step, 1.39, Z - 0.025), World(WX, 1.39, Z - 0.025)],
        Shade(Awning, 0.93 + (Col and 1) * 0.14));
      View.Front(WX, WX + Step, 1.13, 1.21, Z - 0.44, Shade(Awning, 0.79 + (Col and 1) * 0.15));
    end;
  end;
  if Preset = wpResidential then
  begin
    Fence := View.DistantInk(Color($CCC9C1), Z);
    Accent := View.DistantInk(Tint(Color($4A713B), Color($85A34D), Variant), Z);
    View.Front(X0 - 0.08, X1 - 0.39, 0.32, 0.72 + Variant * 0.30, Z - 0.31, Accent);
    View.Front(X0 - 0.12, X1 - 0.39, 0, 0.40, Z - 0.47, Fence);
    View.Front(X0 - 0.12, X1 - 0.39, 0.23, 0.247, Z - 0.471, Shade(Fence, 0.83));
    if Side <> 0 then
    begin
      View.Side(InnerX - Side * 0.22, 0.33, 0.69 + Variant * 0.24,
        Z + 0.15, BackZ - 0.08, Shade(Accent, 0.92));
      View.Side(InnerX - Side * 0.37, 0, 0.39, Z + 0.15, BackZ - 0.08, Shade(Fence, 0.92));
    end;
  end;
end;

procedure DrawRoadside(const View: TDriveView; const Settings: TDriveSettings;
  const Palette: TDrivePalette; Index: Integer; Z0: Double);
var
  Side, Slot, Channel: Integer;
  Built: Boolean;
  Inner, Gap, Lane, X, Z, Presence, Form, Ratio, LotDensity: Double;
begin
  Built := Settings.Preset in [wpResidential, wpShopping, wpOffice];
  if Built then
  begin
    Inner := View.RoadHalf + View.SidewalkWidth + 1.72;
    Gap := 4.35;
    if Settings.Preset = wpOffice then Gap := 3.45;
  end
  else
  begin
    Inner := View.RoadHalf + View.SidewalkWidth + 1.14;
    Gap := 2.65;
  end;
  Ratio := Settings.Density * 0.01;
  for Side in SIDES do
  begin
    Channel := 120 + (Side + 1) * 40;
    if Settings.Preset in [wpRoad, wpCountry] then
      DrawPost(View, Side * (View.RoadHalf + 0.37), Z0 + 0.43, Palette, Settings.Preset);
    for Slot := 2 downto 0 do
    begin
      Presence := SceneNoise(View.Seed, Index, Channel + Slot * 3);
      Form := SceneNoise(View.Seed, Index, Channel + Slot * 3 + 1);
      LotDensity := Ratio;
      if Slot > 0 then LotDensity := Ratio * (0.57 - Slot * 0.12);
      if Settings.Preset = wpOffice then
      begin
        if Slot = 0 then LotDensity := Min(1, Ratio * 1.29)
        else LotDensity := Ratio * (0.91 - Slot * 0.12);
      end;
      if Presence >= LotDensity then Continue;
      Z := Z0 + 0.88 + Slot * 0.48 + 0.85 *
        SceneNoise(View.Seed, Index, Channel + Slot * 3 + 2);
      Lane := 0.70 + Slot * Gap + 0.75 * Form;
      X := Side * (Inner + Lane);
      if Abs(View.Lateral(X, Z)) > (Z + 3) * View.CenterX / View.Focal + 3 then Continue;
      if Built then
        DrawBuilding(View, Settings.Preset, Palette, X, Z, Form)
      else
        DrawTree(View, X, Z, 2.45 + 3.55 * Form, 1.35 + 1.43 * Form, Presence, Palette,
          Settings.Preset = wpRoad);
    end;
  end;
end;

procedure DrawTunnelLamp(const View: TDriveView; Index, Side: Integer;
  Wall, YWall, YTop, Z: Double);
const
  LampAcross = 0.33;
var
  CenterZ: Double;
  LampInk: TPIXEL_RGBA;
  Ring: Integer;

  function Point(Across, Depth: Double): TWorldPoint;
  begin
    Result := World(Wall * (0.58 + 0.42 * Across), YTop + (YWall - YTop) * Across - 0.027,
      CenterZ + Depth);
  end;

  procedure Glow(HalfWidth, HalfLength, Opacity: Double);
  begin
    View.Face([Point(LampAcross - HalfWidth, -HalfLength * 0.5),
      Point(LampAcross - HalfWidth * 0.55, -HalfLength),
      Point(LampAcross + HalfWidth * 0.55, -HalfLength),
      Point(LampAcross + HalfWidth, -HalfLength * 0.5),
      Point(LampAcross + HalfWidth, HalfLength * 0.5),
      Point(LampAcross + HalfWidth * 0.55, HalfLength),
      Point(LampAcross - HalfWidth * 0.55, HalfLength),
      Point(LampAcross - HalfWidth, HalfLength * 0.5)],
      View.DistantInk(LampInk, CenterZ, Opacity));
  end;

begin
  CenterZ := Z + 2.35 + 0.65 * SceneNoise(View.Seed, Index, 240 + Side);
  LampInk := Color(TunnelLampColor(Index, Ord(Side > 0)));
  // 斜めの天井面に光を重ね、器具の周囲だけを照らす。
  for Ring := 0 to 4 do
    Glow(0.31 - Ring * 0.041, 1.09 - Ring * 0.13, 0.025 + Ring * 0.0125);
  View.Face([Point(0.18, -0.44), Point(0.48, -0.44), Point(0.48, 0.44), Point(0.18, 0.44)],
    View.DistantInk(Color($34373A), CenterZ));
  View.Face([Point(0.24, -0.30), Point(0.42, -0.30), Point(0.42, 0.30), Point(0.24, 0.30)],
    View.DistantInk(LampInk, CenterZ));
end;

procedure DrawInterior(const View: TDriveView; const Settings: TDriveSettings;
  const Palette: TDrivePalette; Index: Integer; Z0: Double);
var
  Tunnel, HasPanel: Boolean;
  YTop, YWall, Wall, Z1, Z, X0, X1, X, PanelStart, PanelEnd, LightEnd: Double;
  BaseInk, Ceiling, WallInk, Rail, Feature, Light, Rim, Tile, LowerWall: TPIXEL_RGBA;
  I, Side: Integer;
begin
  Tunnel := Settings.Preset = wpTunnel;
  YTop := 3.25;
  if Tunnel then YTop := 3.72;
  YWall := YTop;
  if Tunnel then YWall := 2.37;
  Z1 := Z0 + DRIVE_CELL;
  Z := Z0 + 0.17;
  Ceiling := View.DistantInk(Color(Palette.Sky), Z0 + DRIVE_CELL * 0.5);
  BaseInk := View.DistantInk(Color(Palette.Structure), Z0 + DRIVE_CELL * 0.5);
  Rail := View.DistantInk(Color(Palette.Trim), Z0 + DRIVE_CELL * 0.5);
  X0 := -View.RoadHalf;
  X1 := View.RoadHalf;
  if Tunnel then
  begin
    X0 := X0 * 0.58;
    X1 := X1 * 0.58;
  end;
  View.Ground(X0, X1, Z0, Z1, Ceiling, YTop);
  for Side in SIDES do
  begin
    Wall := Side * View.RoadHalf;
    if Tunnel then
    begin
      WallInk := Shade(BaseInk, 0.92 + 0.07 * Side);
      LowerWall := View.DistantInk(Shade(Color(Palette.Shoulder), 0.92 + 0.05 * Side),
        Z0 + DRIVE_CELL * 0.5);
      View.Side(Wall, 0, 0.88, Z0, Z1, LowerWall);
      View.Side(Wall, 0.88, YWall, Z0, Z1, WallInk);
      View.Face([World(Wall, YWall, Z0), World(Wall, YWall, Z1),
        World(Wall * 0.58, YTop, Z1), World(Wall * 0.58, YTop, Z0)], Shade(Ceiling, 0.92));
    end
    else
    begin
      WallInk := Shade(BaseInk, 0.958 + 0.025 * Side);
      View.Side(Wall, 0, YWall, Z0, Z1, WallInk);
      if Side < 0 then LowerWall := Color(Palette.Land) else LowerWall := Color(Palette.Shoulder);
      View.Side(Wall, 0.08, 0.88, Z0, Z1,
        View.DistantInk(LowerWall, Z0 + DRIVE_CELL * 0.5));
    end;
    View.Side(Wall, 0.034, 0.11, Z0, Z1, Rail);
    View.Side(Wall, 0.88, 0.923, Z0, Z1, Shade(Rail, 1.16));
    HasPanel := SceneNoise(View.Seed, Index, 211 + Side) < Settings.Density * 0.01;
    if HasPanel and Tunnel then
    begin
      PanelStart := Z + 0.74 + SceneNoise(View.Seed, Index, 219 + Side) * 1.7;
      PanelEnd := PanelStart + 0.56;
      // 腰壁の上に収め、枠・蓋・表示灯を上部の壁と同じ面に描く。
      View.Side(Wall, TUNNEL_PANEL_BOTTOM, TUNNEL_PANEL_TOP, PanelStart, PanelEnd,
        Shade(WallInk, 0.78));
      View.Side(Wall, TUNNEL_PANEL_BOTTOM + 0.035, TUNNEL_PANEL_TOP - 0.035,
        PanelStart + 0.035, PanelEnd - 0.035, Shade(WallInk, 0.96));
      View.Side(Wall, 1.45, 1.51, PanelEnd - 0.19, PanelEnd - 0.13,
        View.DistantInk(Color(TUNNEL_PANEL_INDICATOR), PanelStart));
    end
    else if HasPanel then
    begin
      PanelStart := Z + 0.61;
      PanelEnd := Z1 - 0.65;
      Feature := View.DistantInk(Color(SCHOOL_FRAME), Z + 1.6);
      View.Side(Wall - Side * 0.009, 0.96, 2.52, PanelStart, PanelEnd, Feature);
      if Side > 0 then
        View.Side(Wall - Side * 0.012, 1.03, 2.44, PanelStart + 0.06,
          PanelEnd - 0.06, View.DistantInk(Color(SCHOOL_GLASS), Z + 1.6))
      else
        View.Side(Wall - Side * 0.012, 0.19, 2.44, PanelStart + 0.06,
          PanelEnd - 0.06, View.DistantInk(Color(SCHOOL_DOOR), Z + 1.6));
      for I := 1 to 2 do
      begin
        X := PanelStart + (PanelEnd - PanelStart) * I / 3;
        View.Side(Wall - Side * 0.016, 0.97, 2.51, X - 0.026, X + 0.026, Feature);
      end;
    end;
    // 近端の柱とトンネルのリブを手前に重ねる。
    if Tunnel then
    begin
      Rim := Shade(BaseInk, 0.86);
      View.Front(Wall - 0.077, Wall + 0.077, 0.88, YWall, Z, Rim);
      View.Face([World(Wall - Side * 0.10, YWall, Z), World(Wall + Side * 0.04, YWall, Z),
        World(Wall * 0.58 + Side * 0.04, YTop, Z),
        World(Wall * 0.58 - Side * 0.10, YTop, Z)], Rim);
      DrawTunnelLamp(View, Index, Side, Wall, YWall, YTop, Z);
    end
    else View.Front(Wall - 0.077, Wall + 0.077, 0, YWall, Z, Shade(BaseInk, 1.08));
  end;

  if Tunnel then
    View.Front(X0, X1, YTop - 0.11, YTop + 0.02, Z, Shade(BaseInk, 0.86));
  if not Tunnel then
  begin
    LightEnd := Z + 2.69 + SceneNoise(View.Seed, Index, 240) * 0.63;
    Light := View.DistantInk(Color(Palette.Accent), Z + 1.72);
    Feature := View.DistantInk(Shade(Color(SCHOOL_FRAME), 0.95), Z + 1.72);
    View.Ground(-0.21, 0.21, Z + 1.35, LightEnd, Feature, YTop - 0.017);
    View.Ground(-0.147, 0.147, Z + 1.43, LightEnd - 0.07, Light, YTop - 0.023);
    Tile := View.DistantInk(Shade(Color(Palette.Road), 0.81), Z + 1.72, 0.48);
    for I := 0 to 3 do
      View.Ground(-View.RoadHalf, View.RoadHalf, Z + I * 1.25, Z + I * 1.25 + 0.016, Tile);
    for I := -Ceil(View.RoadHalf / 0.60) to Ceil(View.RoadHalf / 0.60) do
    begin
      X := I * 0.60;
      if Abs(X) + 0.014 < View.RoadHalf then
        View.Ground(X - 0.009, X + 0.009, Z0, Z1, Tile);
    end;
  end
  else if not View.Route.Enabled then
  begin
    Tile := View.DistantInk(Color(Palette.Accent), Z + 1.72, 0.72);
    View.Ground(-0.045, 0.045, Z + 0.42, Z + 2.21, Tile);
  end;
end;

procedure DrawLandscapeCell(const View: TDriveView; const Settings: TDriveSettings;
  const Palette: TDrivePalette; Index: Integer; Z0: Double);
begin
  if IsInterior(Settings.Preset) then
    DrawInterior(View, Settings, Palette, Index, Z0)
  else
  begin
    DrawGroundDetails(View, Settings.Preset, Palette, Index, Z0);
    DrawRoadside(View, Settings, Palette, Index, Z0);
  end;
end;

end.
