// Normal Visualization Shader for DirectX/OpenGL
// 法線可視化シェーダー - ノーマルマップ強度調整対応

cbuffer ConstantBuffer : register(b0)
{
    matrix World;               // ワールド変換行列
    matrix View;                // ビュー変換行列
    matrix Projection;          // プロジェクション変換行列
    float4 CameraPosition;      // カメラ位置
    float NormalMapIntensity;   // ノーマルマップの強度 (0.0 - 2.0)
    float3 padding;
};

// テクスチャとサンプラー
Texture2D NormalMap : register(t0);        // ノーマルマップテクスチャ
SamplerState DefaultSampler : register(s0); // デフォルトサンプラー

// 頂点シェーダーの入力構造体
struct VertexInput
{
    float3 Position : POSITION;    // ローカル座標での位置
    float3 Normal : NORMAL;        // 法線ベクトル
    float3 Tangent : TANGENT;      // タンジェントベクトル
    float2 TexCoord : TEXCOORD0;   // テクスチャ座標
};

// 頂点シェーダーの出力構造体（ピクセルシェーダーの入力）
struct VertexOutput
{
    float4 Position : SV_POSITION;     // スクリーン座標での位置
    float3 WorldPosition : TEXCOORD0;  // ワールド座標での位置
    float3 WorldNormal : TEXCOORD1;    // ワールド座標での法線
    float3 WorldTangent : TEXCOORD2;   // ワールド座標でのタンジェント
    float3 WorldBitangent : TEXCOORD3; // ワールド座標でのバイタンジェント
    float2 TexCoord : TEXCOORD4;       // テクスチャ座標
};

// 頂点シェーダー
VertexOutput VSMain(VertexInput input)
{
    VertexOutput output;
    
    // ワールド座標に変換
    float4 worldPos = mul(float4(input.Position, 1.0f), World);
    output.WorldPosition = worldPos.xyz;
    
    // ビュー・プロジェクション変換を適用
    float4 viewPos = mul(worldPos, View);
    output.Position = mul(viewPos, Projection);
    
    // 法線、タンジェント、バイタンジェントをワールド座標に変換
    output.WorldNormal = normalize(mul(input.Normal, (float3x3)World));
    output.WorldTangent = normalize(mul(input.Tangent, (float3x3)World));
    
    // バイタンジェントを計算
    output.WorldBitangent = normalize(cross(output.WorldNormal, output.WorldTangent));
    
    // テクスチャ座標をそのまま渡す
    output.TexCoord = input.TexCoord;
    
    return output;
}

// ノーマルマップからタンジェント空間の法線を取得し、強度を調整する関数
float3 GetAdjustedNormalFromMap(float2 texCoord, float intensity)
{
    // ノーマルマップから法線を取得 (0-1 range)
    float3 normalMap = NormalMap.Sample(DefaultSampler, texCoord).rgb;
    
    // -1から1の範囲に変換
    normalMap = normalMap * 2.0f - 1.0f;
    
    // 強度を調整（XYを調整、Zは正規化で自動調整）
    normalMap.xy *= intensity;
    
    // Zを再計算して正規化
    normalMap.z = sqrt(max(0.0f, 1.0f - dot(normalMap.xy, normalMap.xy)));
    
    return normalize(normalMap);
}

// タンジェント空間からワールド空間への変換
float3 TangentToWorldNormal(float3 tangentNormal, float3 worldNormal, float3 worldTangent, float3 worldBitangent)
{
    // TBN行列を構築
    float3x3 TBN = float3x3(
        worldTangent,
        worldBitangent,
        worldNormal
    );
    
    // タンジェント空間の法線をワールド空間に変換
    return normalize(mul(tangentNormal, TBN));
}

// 視点方向に基づく色の計算
float3 CalculateViewBasedColor(float3 worldNormal, float3 viewDirection)
{
    // 法線と視点方向の内積を計算
    float viewDot = dot(worldNormal, viewDirection);
    
    // 内積値を0-1の範囲にマップ
    float normalizedDot = viewDot * 0.5f + 0.5f;
    
    // 色を計算：
    // - 視点に向いている面：暖色系（赤-オレンジ）
    // - 視点から離れている面：寒色系（青-紫）
    float3 warmColor = float3(1.0f, 0.5f, 0.2f);  // オレンジ
    float3 coolColor = float3(0.2f, 0.5f, 1.0f);  // 青
    
    return lerp(coolColor, warmColor, normalizedDot);
}

// 法線の可視化色を計算（デバッグ用）
float3 VisualizeNormal(float3 normal)
{
    // 法線ベクトルを色として表示（-1から1を0から1にマップ）
    return normal * 0.5f + 0.5f;
}

// ピクセルシェーダー
float4 PSMain(VertexOutput input) : SV_TARGET
{
    // 視点方向を計算
    float3 viewDirection = normalize(CameraPosition.xyz - input.WorldPosition);
    
    // ベースとなるワールド空間の法線
    float3 baseWorldNormal = normalize(input.WorldNormal);
    
    // ノーマルマップからタンジェント空間の法線を取得（強度調整済み）
    float3 tangentNormal = GetAdjustedNormalFromMap(input.TexCoord, NormalMapIntensity);
    
    // タンジェント空間からワールド空間に変換
    float3 finalWorldNormal = TangentToWorldNormal(
        tangentNormal,
        baseWorldNormal,
        normalize(input.WorldTangent),
        normalize(input.WorldBitangent)
    );
    
    // 視点方向に基づく色を計算
    float3 viewBasedColor = CalculateViewBasedColor(finalWorldNormal, viewDirection);
    
    // 法線の直接可視化（オプション - デバッグ用）
    float3 normalVisualization = VisualizeNormal(finalWorldNormal);
    
    // 最終色を決定
    // メインの色は視点ベースの色を使用し、
    // 法線の可視化を少し混ぜることで詳細を強調
    float3 finalColor = lerp(viewBasedColor, normalVisualization, 0.3f);
    
    return float4(finalColor, 1.0f);
}

// エントリーポイントの定義（DirectX用）
// 異なるシェーダーモデルやプラットフォームでの互換性のため

// シェーダーモデル 5.0 用のエントリーポイント
VertexOutput vs_main(VertexInput input) : SV_POSITION
{
    return VSMain(input);
}

float4 ps_main(VertexOutput input) : SV_TARGET
{
    return PSMain(input);
}

/*
使用方法とパラメータ説明:

1. NormalMapIntensity パラメータ:
   - 0.0: ノーマルマップの効果なし（ベース法線のみ）
   - 1.0: 標準のノーマルマップ強度
   - 2.0: ノーマルマップの効果を強調

2. 色の意味:
   - 暖色系（赤-オレンジ）: 視点に向いている面
   - 寒色系（青-紫）: 視点から離れている面
   - 色の変化で表面の向きが分かる

3. 必要なリソース:
   - ノーマルマップテクスチャ（t0レジスタ）
   - 頂点データ（Position, Normal, Tangent, TexCoord）

4. DirectX/OpenGL互換性:
   - HLSLベースですがGLSL変換が容易な構造
   - セマンティクスとレジスタ指定を使用
*/