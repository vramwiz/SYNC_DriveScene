unit DriveScene_Raster;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// スキャンラインによる RGBA 図形描画と、移動中の時間サンプルの合成。

interface

uses AviUtl2FilterTypes;

type
  TDrivePoint = record
    X, Y: Double;
  end;

  TDriveRaster = class
  private
    FWidth, FHeight: Integer;
    FPixels: array of TPIXEL_RGBA;
    procedure Blend(Pixel: PPIXEL_RGBA; const Ink: TPIXEL_RGBA; Alpha: Integer);
  public
    // 自身が所有する画素配列を再利用し、透明なフレームを作る。
    procedure Clear(Width, Height: Integer);
    // 画素行の半開区間 [Left, Right) をクリップし、端の画素だけ面積で補間する。
    procedure Span(Y: Integer; Left, Right: Double; const Ink: TPIXEL_RGBA);
    // 画素座標の凸多角形を非乗算 RGBA で現在のフレームへ合成する。
    procedure Polygon(const Vertices: array of TDrivePoint; const Ink: TPIXEL_RGBA);
    // 同寸法の前後フレームを借り、アルファ乗算値で加重平均して自身だけを書き換える。
    procedure AverageExposure(const Before, After: TDriveRaster);
    // 別ラスタからカメラのロールと振動を適用し、画面の四隅まで描く。
    procedure TransformFrom(const Source: TDriveRaster; Angle, ShiftX, ShiftY: Double);
    // アドレスは次回の Clear またはインスタンスの解放まで有効。
    function Data: PPIXEL_RGBA;
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
  end;

// $RRGGBB を不透明な画素色へ変換する。色補間・明度調整では元のアルファを維持する。
function Color(RGB: Cardinal): TPIXEL_RGBA;
function Tint(const Base, Target: TPIXEL_RGBA; Amount: Double): TPIXEL_RGBA;
function Shade(const Base: TPIXEL_RGBA; Brightness: Double): TPIXEL_RGBA;
function Point2(X, Y: Double): TDrivePoint;

implementation

uses System.Math;

function Color(RGB: Cardinal): TPIXEL_RGBA;
begin
  Result.R := (RGB shr 16) and 255;
  Result.G := (RGB shr 8) and 255;
  Result.B := RGB and 255;
  Result.A := 255;
end;

function Tint(const Base, Target: TPIXEL_RGBA; Amount: Double): TPIXEL_RGBA;
begin
  Result.R := Round(Base.R + (Target.R - Base.R) * Amount);
  Result.G := Round(Base.G + (Target.G - Base.G) * Amount);
  Result.B := Round(Base.B + (Target.B - Base.B) * Amount);
  Result.A := Base.A;
end;

function Shade(const Base: TPIXEL_RGBA; Brightness: Double): TPIXEL_RGBA;
begin
  Result.R := Min(255, Round(Base.R * Brightness));
  Result.G := Min(255, Round(Base.G * Brightness));
  Result.B := Min(255, Round(Base.B * Brightness));
  Result.A := Base.A;
end;

function Point2(X, Y: Double): TDrivePoint;
begin
  Result.X := X;
  Result.Y := Y;
end;

procedure TDriveRaster.Clear(Width, Height: Integer);
begin
  FWidth := Width;
  FHeight := Height;
  SetLength(FPixels, Width * Height);
  FillChar(FPixels[0], Length(FPixels) * SizeOf(TPIXEL_RGBA), 0);
end;

procedure TDriveRaster.Blend(Pixel: PPIXEL_RGBA; const Ink: TPIXEL_RGBA; Alpha: Integer);
var
  Prev, Total: Integer;
begin
  if Alpha <= 0 then Exit;
  if (Alpha >= 255) or (Pixel^.A = 0) then
  begin
    Pixel^ := Ink;
    Pixel^.A := Alpha;
    Exit;
  end;
  Prev := (Pixel^.A * (255 - Alpha) + 127) div 255;
  Total := Alpha + Prev;
  Pixel^.R := (Integer(Ink.R) * Alpha + Pixel^.R * Prev + Total div 2) div Total;
  Pixel^.G := (Integer(Ink.G) * Alpha + Pixel^.G * Prev + Total div 2) div Total;
  Pixel^.B := (Integer(Ink.B) * Alpha + Pixel^.B * Prev + Total div 2) div Total;
  Pixel^.A := Total;
end;

procedure TDriveRaster.Span(Y: Integer; Left, Right: Double; const Ink: TPIXEL_RGBA);
var
  StartX, StopX, Row, X: Integer;
  P: PPIXEL_RGBA;
begin
  if (Ink.A = 0) or (Y < 0) or (Y >= FHeight) then Exit;
  Left := Max(0, Left);
  Right := Min(FWidth, Right);
  if Right <= Left then Exit;
  Row := Y * FWidth;
  if Right - Left < 1 then
  begin
    StartX := Floor(Left);
    if Right <= StartX + 1 then
    begin
      Blend(@FPixels[Row + StartX], Ink, Round(Ink.A * (Right - Left)));
      Exit;
    end;
  end;
  StartX := Ceil(Left);
  StopX := Floor(Right);
  if Left < StartX then
    Blend(@FPixels[Row + StartX - 1], Ink, Round(Ink.A * (StartX - Left)));
  if Right > StopX then
    Blend(@FPixels[Row + StopX], Ink, Round(Ink.A * (Right - StopX)));
  if StopX <= StartX then Exit;
  P := @FPixels[Row + StartX];
  if Ink.A = 255 then
    for X := StartX to StopX - 1 do
    begin
      P^ := Ink;
      Inc(P);
    end
  else
    for X := StartX to StopX - 1 do
    begin
      Blend(P, Ink, Ink.A);
      Inc(P);
    end;
end;

procedure TDriveRaster.Polygon(const Vertices: array of TDrivePoint; const Ink: TPIXEL_RGBA);
var
  Top, Bottom, Lo, Hi, SampleY, X: Double;
  Left, Right: Double;
  I, J, Y, Hits: Integer;
  RowInk: TPIXEL_RGBA;
begin
  if (Length(Vertices) < 3) or (Ink.A = 0) then Exit;
  Top := Vertices[0].Y;
  Bottom := Top;
  for I := 1 to High(Vertices) do
  begin
    Top := Min(Top, Vertices[I].Y);
    Bottom := Max(Bottom, Vertices[I].Y);
  end;
  RowInk := Ink;
  // 景観の図形は凸形状。外周の交点 2 つで走査行を塗る。
  for Y := Floor(Max(0, Top)) to Ceil(Min(FHeight, Bottom)) - 1 do
  begin
    Lo := Max(Y, Top);
    Hi := Min(Y + 1, Bottom);
    SampleY := (Lo + Hi) * 0.5;
    Left := FWidth;
    Right := 0;
    Hits := 0;
    J := High(Vertices);
    for I := 0 to High(Vertices) do
    begin
      if (Vertices[I].Y > SampleY) <> (Vertices[J].Y > SampleY) then
      begin
        X := Vertices[I].X + (Vertices[J].X - Vertices[I].X) *
          (SampleY - Vertices[I].Y) / (Vertices[J].Y - Vertices[I].Y);
        Left := Min(Left, X);
        Right := Max(Right, X);
        Inc(Hits);
      end;
      J := I;
    end;
    if Hits >= 2 then
    begin
      RowInk.A := Round(Ink.A * (Hi - Lo));
      Span(Y, Left, Right, RowInk);
    end;
  end;
end;

procedure TDriveRaster.AverageExposure(const Before, After: TDriveRaster);
var
  I, A0, A1, A2, Total: Integer;
  Center, Prev, Next: TPIXEL_RGBA;
begin
  for I := 0 to High(FPixels) do
  begin
    Center := FPixels[I];
    Prev := Before.FPixels[I];
    Next := After.FPixels[I];
    if (Cardinal(Center) = Cardinal(Prev)) and (Cardinal(Center) = Cardinal(Next)) then Continue;
    A0 := 2 * Integer(Center.A);
    A1 := Prev.A;
    A2 := Next.A;
    Total := A0 + A1 + A2;
    if Total = 1020 then
    begin
      FPixels[I].R := (2 * Integer(Center.R) + Prev.R + Next.R + 2) shr 2;
      FPixels[I].G := (2 * Integer(Center.G) + Prev.G + Next.G + 2) shr 2;
      FPixels[I].B := (2 * Integer(Center.B) + Prev.B + Next.B + 2) shr 2;
    end
    else if Total >= 2 then
    begin
      FPixels[I].R := (Center.R * A0 + Prev.R * A1 + Next.R * A2 + Total div 2) div Total;
      FPixels[I].G := (Center.G * A0 + Prev.G * A1 + Next.G * A2 + Total div 2) div Total;
      FPixels[I].B := (Center.B * A0 + Prev.B * A1 + Next.B * A2 + Total div 2) div Total;
      FPixels[I].A := (Total + 2) shr 2;
    end
    else
      FPixels[I] := Default(TPIXEL_RGBA);
  end;
end;

procedure TDriveRaster.TransformFrom(const Source: TDriveRaster; Angle, ShiftX, ShiftY: Double);
var
  HalfW, HalfH, Zoom, C, S, Y, StartX, StartY: Double;
  W, H, Row, Col, X0, Y0, FX, FY, StepX, StepY, U, V, Index: Integer;
  A, B, D, E: TPIXEL_RGBA;
  WA, WB, WD, WE, Total: Integer;
  OutPixel: PPIXEL_RGBA;
begin
  W := Source.Width;
  H := Source.Height;
  FWidth := W;
  FHeight := H;
  SetLength(FPixels, W * H);

  HalfW := (W - 1) * 0.5;
  HalfH := (H - 1) * 0.5;
  SinCos(Angle, S, C);
  // 逆変換の四隅が入力内に収まる倍率。0.09 画素は固定小数点の丸め幅。
  Zoom := Max((Abs(C) * HalfW + Abs(S) * HalfH + Abs(ShiftX)) / (HalfW - 0.09),
    (Abs(S) * HalfW + Abs(C) * HalfH + Abs(ShiftY)) / (HalfH - 0.09));
  C := C / Zoom;
  S := S / Zoom;
  StartX := HalfW - C * HalfW - ShiftX / Zoom;
  StartY := HalfH + S * HalfW - ShiftY / Zoom;
  StepX := Round(C * 65536);
  StepY := Round(-S * 65536);
  OutPixel := @FPixels[0];
  for Row := 0 to H - 1 do
  begin
    Y := Row - HalfH;
    FX := Round((StartX + S * Y) * 65536);
    FY := Round((StartY + C * Y) * 65536);
    for Col := 0 to W - 1 do
    begin
      X0 := FX shr 16;
      Y0 := FY shr 16;
      U := (FX shr 8) and 255;
      V := (FY shr 8) and 255;
      Index := Y0 * W + X0;
      A := Source.FPixels[Index];
      B := Source.FPixels[Index + 1];
      D := Source.FPixels[Index + W];
      E := Source.FPixels[Index + W + 1];
      if (Cardinal(A) = Cardinal(B)) and (Cardinal(A) = Cardinal(D)) and
        (Cardinal(A) = Cardinal(E)) then OutPixel^ := A
      else
      begin
        WA := (256 - U) * (256 - V);
        WB := U * (256 - V);
        WD := (256 - U) * V;
        WE := U * V;
        if (A.A = B.A) and (A.A = D.A) and (A.A = E.A) then
        begin
          OutPixel^.R := (A.R * WA + B.R * WB + D.R * WD + E.R * WE + 32768) shr 16;
          OutPixel^.G := (A.G * WA + B.G * WB + D.G * WD + E.G * WE + 32768) shr 16;
          OutPixel^.B := (A.B * WA + B.B * WB + D.B * WD + E.B * WE + 32768) shr 16;
          OutPixel^.A := A.A;
        end
        else
        begin
          WA := WA * A.A;
          WB := WB * B.A;
          WD := WD * D.A;
          WE := WE * E.A;
          Total := WA + WB + WD + WE;
          OutPixel^ := Default(TPIXEL_RGBA);
          // 16 ビットの重みと色・アルファの積和は符号付き 32 ビットに収まらない。
          if Total >= 32768 then
          begin
            OutPixel^.R := (Int64(A.R) * WA + Int64(B.R) * WB + Int64(D.R) * WD +
              Int64(E.R) * WE + Total div 2) div Total;
            OutPixel^.G := (Int64(A.G) * WA + Int64(B.G) * WB + Int64(D.G) * WD +
              Int64(E.G) * WE + Total div 2) div Total;
            OutPixel^.B := (Int64(A.B) * WA + Int64(B.B) * WB + Int64(D.B) * WD +
              Int64(E.B) * WE + Total div 2) div Total;
            OutPixel^.A := (Total + 32768) shr 16;
          end;
        end;
      end;
      Inc(OutPixel);
      Inc(FX, StepX);
      Inc(FY, StepY);
    end;
  end;
end;

function TDriveRaster.Data: PPIXEL_RGBA;
begin
  Result := @FPixels[0];
end;

end.
