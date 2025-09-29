Shader "Custom/NormalVisualization"
{
    Properties
    {
        _NormalMap ("Normal Map", 2D) = "bump" {}
        _NormalMapIntensity ("Normal Map Intensity", Range(0.0, 2.0)) = 1.0
        [Toggle] _ShowNormalVisualization ("Show Normal Visualization", Float) = 0.3
        [Enum(View Based,0,Direct Normal,1,Mixed,2)] _ColorMode ("Color Mode", Float) = 2
    }

    SubShader
    {
        Tags 
        { 
            "RenderType"="Opaque" 
            "RenderPipeline"="UniversalPipeline"
            "Queue"="Geometry"
        }
        LOD 200

        Pass
        {
            Name "NormalVisualization"
            Tags { "LightMode"="UniversalForward" }

            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_instancing
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS_CASCADE

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            // Properties
            TEXTURE2D(_NormalMap);
            SAMPLER(sampler_NormalMap);
            
            CBUFFER_START(UnityPerMaterial)
                float4 _NormalMap_ST;
                float _NormalMapIntensity;
                float _ShowNormalVisualization;
                float _ColorMode;
            CBUFFER_END

            // 頂点シェーダーの入力構造体
            struct Attributes
            {
                float4 positionOS : POSITION;     // オブジェクト空間での位置
                float3 normalOS : NORMAL;         // オブジェクト空間での法線
                float4 tangentOS : TANGENT;       // オブジェクト空間でのタンジェント（w成分含む）
                float2 uv : TEXCOORD0;            // テクスチャ座標
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            // 頂点シェーダーの出力構造体（フラグメントシェーダーの入力）
            struct Varyings
            {
                float4 positionCS : SV_POSITION;      // クリップ空間での位置
                float3 positionWS : TEXCOORD0;        // ワールド空間での位置
                float3 normalWS : TEXCOORD1;          // ワールド空間での法線
                float3 tangentWS : TEXCOORD2;         // ワールド空間でのタンジェント
                float3 bitangentWS : TEXCOORD3;       // ワールド空間でのバイタンジェント
                float2 uv : TEXCOORD4;                // テクスチャ座標
                UNITY_VERTEX_INPUT_INSTANCE_ID
                UNITY_VERTEX_OUTPUT_STEREO
            };

            // 頂点シェーダー
            Varyings vert(Attributes input)
            {
                Varyings output = (Varyings)0;
                
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_TRANSFER_INSTANCE_ID(input, output);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(output);
                
                // ワールド空間での位置を計算
                VertexPositionInputs vertexInput = GetVertexPositionInputs(input.positionOS.xyz);
                output.positionCS = vertexInput.positionCS;
                output.positionWS = vertexInput.positionWS;
                
                // ワールド空間での法線とタンジェントを計算
                VertexNormalInputs normalInput = GetVertexNormalInputs(input.normalOS, input.tangentOS);
                output.normalWS = normalInput.normalWS;
                output.tangentWS = normalInput.tangentWS;
                output.bitangentWS = normalInput.bitangentWS;
                
                // テクスチャ座標を変換
                output.uv = TRANSFORM_TEX(input.uv, _NormalMap);
                
                return output;
            }

            // ノーマルマップからタンジェント空間の法線を取得し、強度を調整する関数
            float3 GetAdjustedNormalFromMap(float2 texCoord, float intensity)
            {
                // Unityのノーマルマップサンプリング関数を使用
                float4 normalMap = SAMPLE_TEXTURE2D(_NormalMap, sampler_NormalMap, texCoord);
                
                // UnityのUnpackNormalScale関数を使用（DXT5nm対応）
                float3 tangentSpaceNormal = UnpackNormalScale(normalMap, intensity);
                
                return tangentSpaceNormal;
            }

            // タンジェント空間からワールド空間への変換
            float3 TangentToWorldNormal(float3 tangentNormal, float3 worldNormal, float3 worldTangent, float3 worldBitangent)
            {
                // Unityの標準的なTBN変換を使用
                return TransformTangentToWorld(tangentNormal, float3x3(worldTangent, worldBitangent, worldNormal));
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

            // フラグメントシェーダー
            float4 frag(Varyings input) : SV_Target
            {
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);
                
                // カメラ方向を計算（Unityの組み込み関数を使用）
                float3 viewDirection = GetWorldSpaceViewDir(input.positionWS);
                viewDirection = normalize(viewDirection);
                
                // ベースとなるワールド空間の法線
                float3 baseWorldNormal = normalize(input.normalWS);
                
                // ノーマルマップからタンジェント空間の法線を取得（強度調整済み）
                float3 tangentNormal = GetAdjustedNormalFromMap(input.uv, _NormalMapIntensity);
                
                // タンジェント空間からワールド空間に変換
                float3 finalWorldNormal = TangentToWorldNormal(
                    tangentNormal,
                    baseWorldNormal,
                    normalize(input.tangentWS),
                    normalize(input.bitangentWS)
                );
                
                // 色モードに基づいて最終色を決定
                float3 finalColor;
                
                if (_ColorMode == 0) // View Based
                {
                    finalColor = CalculateViewBasedColor(finalWorldNormal, viewDirection);
                }
                else if (_ColorMode == 1) // Direct Normal
                {
                    finalColor = VisualizeNormal(finalWorldNormal);
                }
                else // Mixed
                {
                    float3 viewBasedColor = CalculateViewBasedColor(finalWorldNormal, viewDirection);
                    float3 normalVisualization = VisualizeNormal(finalWorldNormal);
                    finalColor = lerp(viewBasedColor, normalVisualization, _ShowNormalVisualization);
                }
                
                return float4(finalColor, 1.0f);
            }

            ENDHLSL
        }
    }

    // Built-in Render Pipeline用のフォールバック
    SubShader
    {
        Tags { "RenderType"="Opaque" }
        LOD 200

        Pass
        {
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_instancing
            
            #include "UnityCG.cginc"

            sampler2D _NormalMap;
            float4 _NormalMap_ST;
            float _NormalMapIntensity;
            float _ShowNormalVisualization;
            float _ColorMode;

            struct appdata
            {
                float4 vertex : POSITION;
                float3 normal : NORMAL;
                float4 tangent : TANGENT;
                float2 uv : TEXCOORD0;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
                float3 worldPos : TEXCOORD0;
                float3 worldNormal : TEXCOORD1;
                float3 worldTangent : TEXCOORD2;
                float3 worldBitangent : TEXCOORD3;
                float2 uv : TEXCOORD4;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            v2f vert(appdata v)
            {
                v2f o;
                UNITY_SETUP_INSTANCE_ID(v);
                UNITY_TRANSFER_INSTANCE_ID(v, o);
                
                o.pos = UnityObjectToClipPos(v.vertex);
                o.worldPos = mul(unity_ObjectToWorld, v.vertex).xyz;
                o.worldNormal = UnityObjectToWorldNormal(v.normal);
                o.worldTangent = UnityObjectToWorldDir(v.tangent.xyz);
                o.worldBitangent = cross(o.worldNormal, o.worldTangent) * v.tangent.w;
                o.uv = TRANSFORM_TEX(v.uv, _NormalMap);
                
                return o;
            }

            float3 GetAdjustedNormalFromMapBuiltin(float2 texCoord, float intensity)
            {
                float4 normalMap = tex2D(_NormalMap, texCoord);
                return UnpackScaleNormal(normalMap, intensity);
            }

            float3 TangentToWorldNormalBuiltin(float3 tangentNormal, float3 worldNormal, float3 worldTangent, float3 worldBitangent)
            {
                float3x3 TBN = float3x3(worldTangent, worldBitangent, worldNormal);
                return normalize(mul(tangentNormal, TBN));
            }

            float3 CalculateViewBasedColorBuiltin(float3 worldNormal, float3 viewDirection)
            {
                float viewDot = dot(worldNormal, viewDirection);
                float normalizedDot = viewDot * 0.5f + 0.5f;
                float3 warmColor = float3(1.0f, 0.5f, 0.2f);
                float3 coolColor = float3(0.2f, 0.5f, 1.0f);
                return lerp(coolColor, warmColor, normalizedDot);
            }

            float3 VisualizeNormalBuiltin(float3 normal)
            {
                return normal * 0.5f + 0.5f;
            }

            fixed4 frag(v2f i) : SV_Target
            {
                UNITY_SETUP_INSTANCE_ID(i);
                
                float3 viewDirection = normalize(_WorldSpaceCameraPos - i.worldPos);
                float3 baseWorldNormal = normalize(i.worldNormal);
                float3 tangentNormal = GetAdjustedNormalFromMapBuiltin(i.uv, _NormalMapIntensity);
                float3 finalWorldNormal = TangentToWorldNormalBuiltin(
                    tangentNormal,
                    baseWorldNormal,
                    normalize(i.worldTangent),
                    normalize(i.worldBitangent)
                );
                
                float3 finalColor;
                if (_ColorMode == 0)
                {
                    finalColor = CalculateViewBasedColorBuiltin(finalWorldNormal, viewDirection);
                }
                else if (_ColorMode == 1)
                {
                    finalColor = VisualizeNormalBuiltin(finalWorldNormal);
                }
                else
                {
                    float3 viewBasedColor = CalculateViewBasedColorBuiltin(finalWorldNormal, viewDirection);
                    float3 normalVisualization = VisualizeNormalBuiltin(finalWorldNormal);
                    finalColor = lerp(viewBasedColor, normalVisualization, _ShowNormalVisualization);
                }
                
                return fixed4(finalColor, 1.0f);
            }
            ENDCG
        }
    }
    
    FallBack "Diffuse"
}

/*
Unity最適化版 法線可視化シェーダー

使用方法とパラメータ説明:

1. Normal Map Intensity パラメータ:
   - 0.0: ノーマルマップの効果なし（ベース法線のみ）
   - 1.0: 標準のノーマルマップ強度
   - 2.0: ノーマルマップの効果を強調

2. Color Mode:
   - View Based: 視点方向に基づく色（暖色系/寒色系）
   - Direct Normal: 法線を直接色として表示
   - Mixed: 上記2つの混合

3. Show Normal Visualization:
   - Mixed モード時の混合比率を調整

4. 色の意味（View Based モード）:
   - 暖色系（赤-オレンジ）: 視点に向いている面
   - 寒色系（青-紫）: 視点から離れている面

5. Unity機能:
   - Universal Render Pipeline (URP) 対応
   - Built-in Render Pipeline フォールバック付き
   - GPU Instancing 対応
   - VR/AR (Single Pass Stereo) 対応
   - DXT5nm ノーマルマップ対応

6. 使用手順:
   1. マテリアルにこのシェーダーを適用
   2. Normal Map スロットにノーマルマップを設定
   3. パラメータを調整して法線を可視化

7. 対応Unity バージョン:
   - Unity 2019.3 以降（URP使用時）
   - Unity 5.6 以降（Built-in使用時）
*/