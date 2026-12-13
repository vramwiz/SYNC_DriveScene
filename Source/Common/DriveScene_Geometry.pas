unit DriveScene_Geometry;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 道路座標の投影、近接面でのクリッピング、距離による霞と配置用ハッシュ。

interface

uses AviUtl2FilterTypes, DriveScene_Raster, DriveScene_Route;

const
  DRIVE_NEAR = 0.55;
  DRIVE_CELL = 5.0;
  DRIVE_REPEAT_CELLS = DriveScene_Route.DRIVE_REPEAT_CELLS;

type
  TWorldPoint = record
    X, Y, Z: Double;
  end;

  TDriveView = record
    // 1 露光の間だけ描画器から借りる。Z と Advance はワールド距離、Focal は画素単位。
    Raster: TDriveRaster;
    Route: TDriveRoute;
    CenterX, Horizon, Focal, EyeX, EyeY, RoadHalf, SidewalkWidth, Distance, Advance: Double;
    Seed: Integer;
    SkyColor, FogColor, AmbientLight: TPIXEL_RGBA;
    BuildingLights: Boolean;
    // 道路の横変位を適用済みの X と投影倍率から、画素座標を返す。
    function ScreenX(X, Scale: Double): Double; inline;
    // 道路の曲がりを含む、視点からの横距離。沿道物の可視判定に使う。
    function Lateral(X, Z: Double): Double;
    // 近接面より奥の道路座標を画素座標へ変換する。
    function Project(X, Y, Z: Double): TDrivePoint;
    // 環境光で RGB を調整し、アルファは維持する。
    function AmbientInk(const Ink: TPIXEL_RGBA): TPIXEL_RGBA; inline;
    // 環境光、奥行き Z による霞、局所の不透明度を適用する。
    function DistantInk(const Ink: TPIXEL_RGBA; Z: Double; Opacity: Double = 1): TPIXEL_RGBA;
    // 発光面には霞と局所の不透明度だけを適用する。
    function DistantLight(const Ink: TPIXEL_RGBA; Z: Double; Opacity: Double = 1): TPIXEL_RGBA; inline;
    // 3～8 頂点の凸面を近接面で切り、出力ラスタへ RGBA 合成する。
    procedure Face(const Corners: array of TWorldPoint; const Ink: TPIXEL_RGBA);
    // ワールド座標の矩形を現在のラスタへ描く。Y は地面からの高さ。
    procedure Ground(X0, X1, Z0, Z1: Double; const Ink: TPIXEL_RGBA; Y: Double = 0);
    // 一定奥行きの面と、道路に沿って延びる壁面をラスターに重ねる。
    procedure Front(X0, X1, Y0, Y1, Z: Double; const Ink: TPIXEL_RGBA);
    procedure Side(X, Y0, Y1, Z0, Z1: Double; const Ink: TPIXEL_RGBA);
  end;

  // 横方向の周期配置。X はカメラ移動後のワールド座標。
  TDriveStrip = record
    First, Last: Integer;
    Step, Phase: Double;
    function X(Index: Integer): Double; inline;
  end;

// 指定奥行きの等間隔配置について、はみ出す形状を含む可視区間を返す。
function VisibleStrip(const View: TDriveView; Travel, Z, Step: Double): TDriveStrip;
function World(X, Y, Z: Double): TWorldPoint;
// 入力を 0～1 に制限し、両端で変化率がゼロになる補間係数を返す。
function Smooth01(Value: Double): Double;
// 正の周期に対し、負の座標も 0 以上・周期未満の位置へ戻す。
function WrapPosition(Position, Period: Double): Double;
// 行番号の循環は長い距離の繰り返しと負の移動を同じ配置へ対応させる。
function SceneNoise(Seed, Row, Channel: Integer): Double; inline;

implementation

uses System.Math;

function TDriveStrip.X(Index: Integer): Double;
begin
  Result := Index * Step - Phase;
end;

function VisibleStrip(const View: TDriveView; Travel, Z, Step: Double): TDriveStrip;
var
  HalfWidth, Center: Double;
begin
  Result.Step := Step;
  Result.Phase := WrapPosition(Travel, Step * DRIVE_REPEAT_CELLS);
  if Step * View.Focal / Z < 0.64 then
  begin
    Result.First := 1;
    Result.Last := 0;
    Exit;
  end;
  HalfWidth := View.CenterX / View.Focal * Z;
  Center := View.EyeX + Result.Phase;
  Result.First := Floor((Center - HalfWidth) / Step) - 2;
  Result.Last := Ceil((Center + HalfWidth) / Step) + 2;
end;

function World(X, Y, Z: Double): TWorldPoint;
begin
  Result.X := X;
  Result.Y := Y;
  Result.Z := Z;
end;

function Smooth01(Value: Double): Double;
begin
  Value := EnsureRange(Value, 0.0, 1.0);
  Result := Value * Value * (3 - 2 * Value);
end;

function WrapPosition(Position, Period: Double): Double;
begin
  Result := Frac(Position / Period);
  if Result < 0 then Result := Result + 1;
  Result := Result * Period;
end;

function SceneNoise(Seed, Row, Channel: Integer): Double;
begin
  Result := RouteNoise(Seed, Row, Channel);
end;

function TDriveView.ScreenX(X, Scale: Double): Double;
begin
  Result := CenterX + (X - EyeX) * Scale;
end;

function TDriveView.Lateral(X, Z: Double): Double;
var
  Bend, Rise: Double;
begin
  Route.OffsetAt(Z, Bend, Rise);
  Result := X + Bend - EyeX;
end;

function TDriveView.Project(X, Y, Z: Double): TDrivePoint;
var
  Bend, Rise, Scale: Double;
begin
  Route.OffsetAt(Z, Bend, Rise);
  Scale := Focal / Z;
  Result := Point2(ScreenX(X + Bend, Scale), Horizon + (EyeY - Y - Rise) * Scale);
end;

function TDriveView.AmbientInk(const Ink: TPIXEL_RGBA): TPIXEL_RGBA;
begin
  Result := Ink;
  // 環境光が未設定の昼間と屋内では従来の色を使う。
  if AmbientLight.A = 0 then Exit;
  Result.R := (Integer(Ink.R) * AmbientLight.R + 127) div 255;
  Result.G := (Integer(Ink.G) * AmbientLight.G + 127) div 255;
  Result.B := (Integer(Ink.B) * AmbientLight.B + 127) div 255;
end;

function TDriveView.DistantInk(const Ink: TPIXEL_RGBA; Z, Opacity: Double): TPIXEL_RGBA;
begin
  Result := DistantLight(AmbientInk(Ink), Z, Opacity);
end;

function TDriveView.DistantLight(const Ink: TPIXEL_RGBA; Z, Opacity: Double): TPIXEL_RGBA;
var
  Fade: Double;
begin
  Fade := Smooth01((Z / Distance - 0.27) / 0.73);
  Result := Tint(Ink, FogColor, Fade * 0.82);
  Result.A := Round(Ink.A * Opacity * (1 - Fade));
end;

procedure TDriveView.Face(const Corners: array of TWorldPoint; const Ink: TPIXEL_RGBA);
var
  Points: array[0..15] of TDrivePoint;
  Previous, Current: TWorldPoint;
  I, Count: Integer;
  T: Double;

  procedure AddProjected(X, Y, Z: Double);
  begin
    Points[Count] := Project(X, Y, Z);
    Inc(Count);
  end;

begin
  if (Ink.A = 0) or (Length(Corners) < 3) then Exit;
  Count := 0;
  Previous := Corners[High(Corners)];
  for I := 0 to High(Corners) do
  begin
    Current := Corners[I];
    if (Previous.Z < DRIVE_NEAR) <> (Current.Z < DRIVE_NEAR) then
    begin
      T := (DRIVE_NEAR - Previous.Z) / (Current.Z - Previous.Z);
      AddProjected(Previous.X + (Current.X - Previous.X) * T,
        Previous.Y + (Current.Y - Previous.Y) * T, DRIVE_NEAR);
    end;
    if Current.Z >= DRIVE_NEAR then
      AddProjected(Current.X, Current.Y, Current.Z);
    Previous := Current;
  end;
  if Count >= 3 then
    Raster.Polygon(Slice(Points, Count), Ink);
end;

procedure TDriveView.Ground(X0, X1, Z0, Z1: Double; const Ink: TPIXEL_RGBA; Y: Double);
begin
  Face([World(X0, Y, Z0), World(X1, Y, Z0), World(X1, Y, Z1), World(X0, Y, Z1)], Ink);
end;

procedure TDriveView.Front(X0, X1, Y0, Y1, Z: Double; const Ink: TPIXEL_RGBA);
begin
  Face([World(X0, Y0, Z), World(X1, Y0, Z), World(X1, Y1, Z), World(X0, Y1, Z)], Ink);
end;

procedure TDriveView.Side(X, Y0, Y1, Z0, Z1: Double; const Ink: TPIXEL_RGBA);
begin
  Face([World(X, Y0, Z0), World(X, Y0, Z1), World(X, Y1, Z1), World(X, Y1, Z0)], Ink);
end;

end.
