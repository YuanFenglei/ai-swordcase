# 中国传统四（五）爪龙 · 生图与视频 AI 动作提示词手册

> **定位与设定声明**：本手册针对传统东方无翼中国苍龙/青龙编写，**已彻底剥离亢金龙专属设定**。外形轮廓严格对齐工作台自有 94 骨模型 [L_龙盘旋.glb](../../projects/dragon_sandbox/assets/models/L_龙盘旋.glb) 的视觉结构：细长无翼蛇形龙躯、青碧鳞甲、象牙白横纹腹甲、贯通背脊锯齿背鳍、鹿角双须龙首、四条精悍短肢每足四爪（附五爪一键替换词）与分叉火焰尾鳍。全部提示词按 **动作参考可用性** 编写，中英文均可直接复制投喂主流生图与视频生成模型。

---

## 第 0 节：使用规范与通用防畸变配置

### 0.1 推荐生产工作流

1. **第一步 · 文生图定主体（T2I）**：先用第 1 节【1.1 动作参考基准首帧】或【1.2 多视角设定表】抽卡定下 1 组外观、比例、鳞色一致的基准底图。
2. **第二步 · 图生视频出动作（I2V / 首尾帧控制）**：
    1. **循环待机、游走与独立招式**（第 2 节 12 个状态）：使用 **单图 I2V**，固定上传【1.1 基准首帧】作为起始参考图，复制对应中/英文视频提示词。
    2. **状态过渡与连招转场**（第 3 节 15 个过渡）：优先使用 **首尾帧控制（Start-End Frame）** 或 **主体一致性 I2V**，从已有视频或基准图中截取对应起止姿势做首尾锚点，再填入过渡提示词。
3. **第三步 · 导入 Blender 参考或细分**：将生成的清晰参考视频作为 Blender 视口背景参考面，对照 [setup_blender_spline_ik.py](../../projects/dragon_sandbox/tools/setup_blender_spline_ik.py) 为 6 段脊柱与 6 段尾骨打关键帧并细分润色。

### 0.2 四爪 ↔ 五爪一键替换词

默认提示词采用与当前工程 `L_龙盘旋.glb` 一致的 **四爪** 设定；若需改为皇家 **五爪金龙/五爪青龙**，直接整段查找替换以下词条即可：

| 维度 | 默认（四爪，对齐现有工程） | 替换为五爪（帝王/高阶龙） |
| :--- | :--- | :--- |
| 中文 | `四爪` / `每足四只锐利鹰爪` | `五爪` / `每足五只锐利金鹰爪` |
| English | `four-clawed` / `four sharp talons on each foot` | `five-clawed imperial` / `five sharp talons on each foot` |

### 0.3 动作参考专用拍摄规范（已内置进每条提示词）

1. **绝对锁定机位**：固定三脚架长焦全景，禁止推拉变焦、禁止环绕运镜、禁止切镜，确保每一帧的关节高度、头尾距离可直接测算。
2. **全身无裁切**：任何腾空、翻卷、横扫、倒地动作，从龙角到尾尖必须始终完整留在画面安全区内。
3. **中性灰 3D 网格影棚**：统一采用深灰 3D 透视网格地面，提供高对比地面投影，方便肉眼判断「悬空高度」「四爪触地」「翻腹着地」与「穿地风险」。
4. **轮廓零遮挡**：严禁浓烟、厚云、大团粒子特效覆盖躯干和四肢关节，雷电攻击仅允许细锐小电弧点缀在身侧上方。

### 0.4 通用负向提示词（Negative Prompt）

**中文负向提示词（可直接复制）**：
```text
西方巨龙，蝙蝠翅膀，羽翼，双翼，翅膀残留，短粗蜥蜴体型，多头，断尾，截断头尾，六肢，六爪，多余肢体，镜头切换，镜头晃动，推拉变焦，特写裁切，浓雾遮挡，厚重云层，遮盖身体的烟尘粒子，水墨晕染模糊，卡通Q版，二次元涂鸦，低多边形，肢体融化粘连，运动残影鬼影，文字水印，UI界面边框
```

**English Negative Prompt (Copy-Ready)**:
```text
western dragon, bat wings, feathered wings, wing membranes, stubby lizard body, extra heads, severed tail, cropped head or tail, six limbs, six claws, extra legs, camera cut, shaky cam, zoom in, zoom out, close-up cropping, dense fog, thick clouds, heavy smoke obscuring limbs, blurry ink wash, chibi cartoon, anime sketch, low-poly distortion, fused limbs, motion ghosting, smear frames, text watermark, UI border
```

---

## 第 1 节：中国龙主体文生图提示词（T2I）

### 1.1 动作参考基准首帧（I2V 专用 · 干净灰网格影棚）

- **用途**：作为全部 27 条视频生成提示词的统一首帧或主体参考图，确保整个动作库体型、鳞色、影棚地面与透视完全统一。

**中文提示词**：
```text
传统中国东方青龙全身全景，四肢修长精悍、无翼蛇形长躯（身长约为头长的11倍），全身覆盖细密温润的青碧色龙鳞，腹部为象牙白横纹蛇腹甲，背脊从脑后贯通至尾尖排列锋利青碧色锯齿背鳍。威严中国龙首，向后伸展分叉鹿角，凌厉眉骨与琥珀色炯炯龙目，上吻两侧飘逸纤长双龙须，颊侧与肘膝生有流动青白鬃毛，合口微露利齿。四条短而有力的龙肢，每足四爪（四只锐利暗金鹰爪），细长鞭状龙尾末端呈火焰祥云状分叉尾鳍。龙体呈优雅的水平S形舒展微悬于地面上方，位于干净的3D动画试映影棚内，中性深灰透视网格地面投下清晰完整阴影，柔和三点影棚布光，3/4俯视固定全景机位，头尾完整入画无任何裁切，写实次世代游戏3D渲染质感，背景纯净无雾无杂物。
```

**English Prompt**:
```text
Full-body wide shot of a traditional wingless Chinese eastern azure dragon, slender serpentine torso about 11 head-lengths long, covered in fine jade-teal dragon scales with subtle metallic sheen, ivory-white segmented ventral belly plates, and a continuous row of sharp teal serrated dorsal spines running from behind the head to the tail tip. Majestic Chinese dragon head with backward-sweeping branched deer antlers, fierce brow ridges, glowing amber eyes, two long flowing whiskers from the upper snout, flowing teal-white mane tufts along the cheeks, neck, and elbows, closed jaws hinting at sharp fangs. Four short muscular limbs, four-clawed (four sharp dark-gold eagle talons on each foot), long tapering whip-like tail ending in a flame-cloud forked fin. Posed in an elegant horizontal S-curve hovering slightly above a clean 3D animation studio floor with a neutral dark-gray perspective grid casting a crisp full shadow. Soft three-point studio lighting, fixed 3/4 elevated wide camera angle, entire body from antler tips to tail fin framed with generous margin, realistic next-gen 3D game asset render, clean mist-free background.
```

---

### 1.2 角色多视角设定表（Turnaround Sheet · 主体一致性锁定用）

- **用途**：投喂给支持「多图参考 / 主体库锁定」的视频工具，保证侧面、翻身、俯冲、张口时不走形、不长翅膀。

**中文提示词**：
```text
传统中国东方无翼四爪青龙标准角色三视图设定表，平铺展示同一条龙的正面像、正侧面全身拉伸像与3/4侧面微盘身像。细长无翼蛇形躯干，青碧色菱形龙鳞与象牙白横纹腹甲分区清晰，背部一排整齐锯齿骨鳍，分叉鹿角、纤长双须、颊毛与四条短壮龙肢每足四爪结构严谨一致，尾尖分叉尾鳍完整。纯中性中灰无缝背景，均匀无强烈阴影的工业级模型检查布光，写实游戏资产设定图，超高精度纹理清晰度，无文字标注，无环境杂物。
```

**English Prompt**:
```text
Character turnaround reference sheet of a traditional wingless four-clawed Chinese azure dragon, showing consistent orthographic front view, full-length side profile view, and 3/4 coiled view on a single clean sheet. Slender serpentine body without wings, clearly defined jade-teal diamond scales and ivory-white segmented belly armor, uniform serrated dorsal fin along the entire spine, branched deer antlers, long twin whiskers, cheek and limb mane tufts, four muscular legs with four sharp talons on each foot, and forked flame-shaped tail fin. Solid neutral mid-gray seamless background, even neutral studio clay-check lighting, realistic 3D game character concept sheet, crisp anatomical consistency, no text labels, no props.
```

---

### 1.3 高质感概念展示图（可选 · 写实材质与张口细节参考）

- **用途**：补充龙首张口口腔色调（猩红舌腭与雪白利齿）、鳞片反光以及微电弧受光质感参考。

**中文提示词**：
```text
传统中国东方无翼四爪苍龙高质量3D写实渲染全景，全身舒展盘旋于深灰冷色调暗石板影棚空间，微弱青白色轮廓边缘光勾勒修长无翼身躯与锯齿背鳍。龙头威严微张巨口，露出口腔深红内壁与锋利白齿，双须迎风自然垂摆，青碧龙鳞带玉石与玄铁质感，象牙白腹甲与四足锐利四爪细节分明。极克制的柔和景深，全身完整入画不裁切头尾，无浓雾遮挡，电影级写实渲染。
```

**English Prompt**:
```text
High-detail realistic 3D render of a traditional wingless four-clawed Chinese azure dragon coiled gracefully inside a cool dark-slate studio space, crisp teal-white rim lighting tracing the slender serpentine body and serrated dorsal spines. Majestic head with jaws slightly parted revealing deep crimson inner mouth and sharp white fangs, flowing twin whiskers, jade-and-gunmetal iridescent teal scales, distinct ivory belly plates, and four sharp talons on each foot. Clean full-body framing with no head or tail cropping, zero dense fog, cinematic next-gen game engine look.
```

---

## 第 2 节：12 个核心状态动作 · 视频生成 AI 提示词

> **使用提示**：本节对应 `ac_blueprint.json` 全部 3 层 12 个主体状态。建议上传【1.1 动作参考基准首帧】作为 I2V 起始图；标有「无缝循环」的 4 个状态在首尾过渡中需保持节奏匀速平稳。

### 2.1 `Idle_Air` —— 空中盘旋（P1 空中层）

- **所属层级与循环**：P1 空中盘旋层 · **无缝循环**
- **建议时长与机位**：4–5 秒 · 固定 3/4 俯视全景机位
- **生物力学节拍**：胸腹悬空呈横向 8 字缓步巡航 → 脊柱如水中游蛇般传递柔顺正弦波 → 四肢轻收微随波摆动 → 尾尖画小弧稳定重心后平顺接回起始相位。

**中文视频提示词**：
```text
固定三脚架3/4俯视全景镜头，无任何切镜与变焦。中性深灰3D网格影棚地面上方，一条无翼四爪青碧色中国龙保持高空悬停盘旋待机状态。龙身维持优雅修长的S形在空中缓慢稳定游动，头颈从容微抬并小幅左右顾盼，双须随气流轻柔飘荡；柔和流畅的波浪运动沿着脊柱从颈部向长尾均匀传递，四肢自然半收微摆维持平衡，深灰网格地面投下清晰随动的悬空阴影。匀速舒缓的写实生物力学节奏，首尾姿态呼应适合无缝循环，全身头尾完整入画无遮挡。
```

**English Video Prompt**:
```text
Static tripod 3/4 elevated wide shot, zero camera cuts or zoom. Above a neutral dark-gray 3D grid studio floor, the wingless four-clawed jade-teal Chinese dragon performs a calm hovering idle loop. Its slender serpentine body drifts in a graceful slow S-curve figure-eight in mid-air, head poised steadily with subtle scanning turns and twin whiskers trailing softly. A smooth continuous traveling sine wave ripples down the spine toward the long forked tail tip while the four short limbs stay loosely tucked and subtly counter-balance, casting a clear hovering shadow on the grid floor. Steady serene biomechanical pacing suitable for seamless looping, full body cleanly framed.
```

---

### 2.2 `Move_Approach` —— 游走接近（P1 空中层）

- **所属层级与循环**：P1 空中盘旋层 · **无缝循环**
- **建议时长与机位**：3–4 秒 · 固定 3/4 侧面全景（保留龙体原地推进或微距前移视错觉，确保不跑出画框）
- **生物力学节拍**：头颈压低前探如箭矢锁定前方 → 胸腰与长尾高频强力左右蛇行摆动提供推进感 → 四爪向后紧贴躯干减少阻力。

**中文视频提示词**：
```text
固定三脚架3/4侧俯视全景镜头，无切镜无变焦。无翼四爪青碧中国龙在中性深灰3D网格地面低空高速蛇行游走逼近。龙头与颈部刻意压低前倾、眼神凶狠紧盯前方目标，四条龙肢向后紧贴身侧；自腰背至尾梢爆发出紧凑有力的左右S形高频鞭状摆动，带动长躯如利箭般疾速滑行推进，但整体始终保持在画框中心安全区内完整可见，网格地面投下贴近地面的疾掠长影。凌厉迅捷的捕食巡航质感，动作均匀连贯可循环。
```

**English Video Prompt**:
```text
Static tripod 3/4 side-elevated wide shot, no cuts or zoom. The wingless four-clawed jade-teal Chinese dragon glides rapidly forward low above the neutral dark-gray 3D grid studio floor in an aggressive approach cycle. Head and neck lower and lock steadily forward like a spearhead while all four limbs tuck sleekly backward against the flanks. Tight, high-frequency lateral serpentine S-waves pulse vigorously from the torso through the whip-like tail to generate clear forward propulsion, staying safely centered inside the frame with a fast-skimming low shadow on the grid floor. Predatory, agile locomotion cadence suitable for seamless looping.
```

---

### 2.3 `Atk_Bite` —— 怒冲扑咬（P1 空中层）

- **所属层级与循环**：P1 空中盘旋层 · 单次攻击
- **建议时长与机位**：2.5–3 秒 · 固定 3/4 斜侧全景
- **生物力学节拍**：（0.0–0.6s）上半身弯折蓄势如弓 → （0.6–1.3s）压低龙头爆发式直线前冲，抵达近点张开巨口狠狠合咬 → （1.3–2.5s）咬合后猛然甩头扯动并借尾摆卸力拉回。

**中文视频提示词**：
```text
固定三脚架3/4斜侧全景镜头，不裁切龙身。中性深灰3D网格地面上方，无翼四爪青碧中国龙发动凶猛空中扑咬攻击。起手瞬间龙颈向后紧缩盘曲蓄力，随后压低龙头沿斜下方爆发式疾冲前扑，接近假想目标点时骤然张开露出深红口腔与利齿狠狠向前撕咬合颌；咬实一瞬头部猛烈侧甩带出冲击张力，紧接着胸背微抬、长尾大幅反向甩摆吸收前冲惯性并稳住身位。清晰分明的三拍节奏：蓄势、爆发扑咬、卸力拉回，全身与地面投影清晰可辨。
```

**English Video Prompt**:
```text
Static tripod 3/4 oblique wide shot keeping the full dragon in frame. Above the neutral dark-gray 3D grid studio floor, the wingless four-clawed jade-teal Chinese dragon executes a fierce lunging bite attack. It begins by coiling its neck tightly back like a loaded spring, then drops its head and explodes forward and slightly downward in a rapid straight lunge, snapping its jaws wide open to reveal crimson mouth and white fangs before clamping down sharply. Upon impact, the head whips sideways with fierce snap, followed by an upward chest lift and sweeping tail counter-swing to brake forward momentum. Crisp three-beat timing: coil windup, explosive bite impact, controlled recoil.
```

---

### 2.4 `Atk_TailWhip_Air` —— 高位摆尾（P1 空中层）

- **所属层级与循环**：P1 空中盘旋层 · 单次攻击
- **建议时长与机位**：3 秒 · 固定高空大景深全景（预留上方翻卷高度）
- **生物力学节拍**：（0.0–0.8s）空中前翻翻卷把长尾扬上高点 → （0.8–1.5s）脊柱如长鞭骤然展开，尾尖从高空划出凌厉垂直弧线狠狠抽拍地面 → （1.5–3.0s）反震弹起借势盘回空中。

**中文视频提示词**：
```text
固定三脚架高景深全景镜头，上下留足空间，无切镜。中性深灰3D网格地面上方，无翼四爪青碧中国龙施展高空重型摆尾砸击。龙躯先在半空向前猛烈翻滚盘卷，将细长龙尾高高甩举至头顶正上方制高点；随即腰腹核心爆发拧转，如挥舞巨型长鞭般将整条龙尾由最高处划出一道迅猛的垂直下劈弧线，尾尖分叉尾鳍重重抽打在深灰网格地面上并炸出一瞬反作用力停顿，随后借地面的弹力快速拉升躯干、甩顺龙尾重归高空。重力感与鞭梢甩动极强，全过程不穿地不裁切。
```

**English Video Prompt**:
```text
Static tripod wide high-ceiling shot with generous vertical margin, zero cuts. Above the neutral dark-gray 3D grid studio floor, the wingless four-clawed jade-teal Chinese dragon unleashes an aerial overhead tail slam. First, it somersaults and pitches forward in mid-air, whipping its long tail high above its own head to the peak apex. Then the core snaps violently downward, driving the entire tail like a heavy bullwhip along a fast vertical arc until the forked tail tip slams squarely onto the grid floor with a sharp impact rebound pause, before pulling back up into hovering recovery. Strong whip physics and weight, no floor clipping, full silhouette visible.
```

---

### 2.5 `Idle_Ground` —— 贴地盘踞（地面压迫与破防层）

- **所属层级与循环**：地面压迫与破防层 · **无缝循环**
- **建议时长与机位**：4–5 秒 · 固定 3/4 俯视全景
- **生物力学节拍**：四爪牢牢扣抓网格地面形成稳固支撑 → 躯干以大弧度贴地舒展盘踞 → 头颈高昂警惕微晃、胸肋随沉重呼吸微幅起伏、尾梢贴地轻轻拍扫。

**中文视频提示词**：
```text
固定三脚架3/4俯视全景镜头，无切镜无变焦。中性深灰3D网格地面上，无翼四爪青碧中国龙处于威严的贴地盘踞警戒待机状态。龙腹紧贴近地但不穿模，四条强壮短肢踏实站立，十六只锐利龙爪（四足各四爪）稳稳扣抓地面形成清晰支撑阴影；前半身优雅昂起，龙头高位戒备并随低沉呼吸轻微上下起伏左右窥视，双须轻拂；后半躯与长尾在地面后方摆出大弧度盘踞姿态，仅尾尖贴地轻缓滑动。动作沉稳厚重、首尾自然衔接可无缝循环。
```

**English Video Prompt**:
```text
Static tripod 3/4 elevated wide shot, no cuts or zoom. On the neutral dark-gray 3D grid studio floor, the wingless four-clawed jade-teal Chinese dragon holds a grounded coiled alert idle stance. Its belly hovers cleanly just above the floor while all four muscular legs plant firmly, four sharp talons per foot gripping the grid with solid contact shadows. The upper torso and majestic head rise upright, swaying slightly with slow heavy breaths as it scans left and right, whiskers drifting calmly. The lower body and long tail rest coiled in a wide arc along the floor with only the tail tip gliding gently back and forth. Grounded weight, seamless idle loop.
```

---

### 2.6 `Atk_TailSweep` —— 贴地横扫（地面压迫与破防层）

- **所属层级与循环**：地面压迫与破防层 · 单次攻击
- **建议时长与机位**：3 秒 · 固定高俯视大广角全景（容纳大半径扫尾）
- **生物力学节拍**：（0.0–0.7s）头颈压低转向一侧、尾巴向反侧贴地紧缩蓄力 → （0.7–1.4s）以腰胯为轴驱动长尾贴地暴风横扫超过 180° → （1.4–3.0s）扫击末段惯性甩出余韵并制动停住。

**中文视频提示词**：
```text
固定三脚架高俯视大全景镜头，四周留足扫尾空间，无切镜。中性深灰3D网格地面上，无翼四爪青碧中国龙发动大范围贴地龙尾横扫。起手阶段前肢死死抓紧地面作稳固轴心，头颈下沉向右侧扭转，同时后躯与长尾向相反方向大力收缩蓄满扭转势能；接着腰腹骤然发力甩开，长尾紧贴网格地面上方几厘米处划出一道超过180度的凌厉高速水平横扫大弧线，尾尖如镰刀破风掠过地面阴影，横扫至极限位置后以富有韧性的鞭梢颤动制动收尾。打击半径极大、发力轴心清晰。
```

**English Video Prompt**:
```text
Static tripod high-angle wide shot with wide horizontal margin, no cuts. On the neutral dark-gray 3D grid studio floor, the wingless four-clawed jade-teal Chinese dragon executes a sweeping grounded tail slash. During windup, the forelimbs brace hard against the floor as an anchor, the head lowers and twists right, and the hindquarters coil tightly in the opposite direction. Then the torso snaps explosively, whipping the long tail just centimeters above the grid floor through a fast, wide horizontal arc exceeding 180 degrees. The forked tail tip slices smoothly above its crisp floor shadow and decelerates with a natural elastic whip follow-through.
```

---

### 2.7 `Recovery_Pant` —— 喘息破绽（地面压迫与破防层）

- **所属层级与循环**：地面压迫与破防层 · 弱点暴露状态（可循环或单次）
- **建议时长与机位**：3.5–4 秒 · 固定 3/4 侧前全景
- **生物力学节拍**：重心塌落伏地，双前肢勉强撑住体重 → 龙头力竭低垂近地且半张口喘息 → 胸腹剧烈起伏急促呼吸 → 长尾彻底卸力瘫软贴地仅轻微抽动。

**中文视频提示词**：
```text
固定三脚架3/4侧前全景镜头，无切镜。中性深灰3D网格地面上，无翼四爪青碧中国龙在剧烈进攻后陷入体能透支的喘息破绽状态。整个上半身重心显著下塌，双前肢微颤地勉强支撑着贴近地面的胸躯，威严的龙头疲惫低垂距地面极近，龙颌半张开大口剧烈喘气、双须无力下垂，胸腔与象牙白肋腹随急促呼吸呈现大幅度的剧烈一鼓一瘪起伏；修长龙尾完全失去张力瘫伏在后方网格地面上毫无攻击架势。极度清晰地传递出「耗尽气力、暴露破绽、可被击破」的战斗信号。
```

**English Video Prompt**:
```text
Static tripod 3/4 front-side wide shot, zero camera cuts. On the neutral dark-gray 3D grid studio floor, the wingless four-clawed jade-teal Chinese dragon enters an exhausted recovery panting state after heavy exertion. Its upper torso slumps low over trembling forelimbs bracing against the floor, the heavy head hanging close to the ground with jaws half-open and whiskers drooping slackly. The ribcage and ivory-white belly heave violently in deep, labored breaths, while the long tail lies limp and deflated flat across the grid behind it with zero defensive tension. Clearly communicates vulnerability and stamina depletion.
```

---

### 2.8 `Stagger_Down` —— 破防倒地（地面压迫与破防层）

- **所属层级与循环**：地面压迫与破防层 · 单次硬直倒地与挣扎起身前状态
- **建议时长与机位**：3.5–4 秒 · 固定 3/4 俯视全景
- **生物力学节拍**：（0.0–0.9s）遭受重创失衡向侧方重重砸落地面并翻露出浅白色腹甲 → （0.9–2.5s）倒地硬直中四爪痉挛扒地、头颈贴地痛苦扭动挣扎 → （2.5–4.0s）后躯发力试图翻正但仍处于受创低伏。

**中文视频提示词**：
```text
固定三脚架3/4俯视全景镜头，无切镜无晃动。中性深灰3D网格地面上，无翼四爪青碧中国龙在破绽状态下遭受重击被彻底破防倒地。龙躯失去全部平衡向一侧重重砸落在网格地面上，躯干扭转翻露出大片象牙白横纹蛇腹甲与背侧青碧龙鳞的强烈对比；砸地瞬间龙头与龙角重重磕贴地面震出短暂僵直，四条短肢离地或在地面无序抽搐扒挠、十六只锐利龙爪在空中徒劳张合挣扎，长尾无力甩弹后拖在地面微弱摆动。质感沉重惨烈，贴地砸落清晰且全身不穿出地面网格。
```

**English Video Prompt**:
```text
Static tripod 3/4 elevated wide shot, no cuts or camera shake. On the neutral dark-gray 3D grid studio floor, the wingless four-clawed jade-teal Chinese dragon suffers a stagger break and crashes heavily to the ground. Losing all balance, the serpentine body slams onto its side onto the grid, twisting to prominently expose the pale ivory-white segmented belly armor contrasting against the teal dorsal scales. On impact, the antlered head strikes and rests sideways on the floor in heavy stun while the four legs flail and twitch helplessly, talons clutching at air and ground, and the tail whips loosely to a sluggish twitch. Heavy impact weight without clipping below the floor plane.
```

---

### 2.9 `Idle_Enrage` —— 雷势盘身（P2 狂暴下 P 层）

- **所属层级与循环**：P2 狂暴下 P 层 · **无缝循环**
- **建议时长与机位**：3.5–4 秒 · 固定 3/4 俯视全景
- **生物力学节拍**：比 P1 更紧凑焦躁的高压悬空盘旋 → 头颈昂起微张龙颌露出利齿低吼吐息 → 锯齿背鳍张扬律动 → 高频紧凑蛇摆，体表仅点缀极细微不挡轮廓的游走蓝白电弧。

**中文视频提示词**：
```text
固定三脚架3/4俯视全景镜头，无切镜。中性深灰3D网格地面上方，进入二阶段狂暴状态的无翼四爪青碧中国龙以极具压迫感的姿态悬空盘身戒备。相比平常待机，龙身盘曲得更加紧凑紧绷，头颈高昂且不断做出短促凶狠的掠食性微转，龙口微张露出猩红内颚与雪白獠牙似在低沉咆哮；背脊一排锯齿骨棘微微张立，躯干传递出比一阶段更快更锐利的紧张高频蛇行波浪，四爪半张抓握空气随时准备扑杀。龙脊与龙角边缘仅伴随极细微克制的蓝白小电弧跳动，绝不遮挡龙体与地面阴影，适合无缝循环。
```

**English Video Prompt**:
```text
Static tripod 3/4 elevated wide shot, zero camera cuts. Hovering above the neutral dark-gray 3D grid studio floor, the wingless four-clawed jade-teal Chinese dragon holds an enraged Phase-2 high-tension combat idle. Its serpentine coil is tighter and more aggressive than normal, head raised sharply with predatory micro-snaps and jaws slightly parted revealing crimson gums and fangs in a silent snarl. Dorsal spines bristle tautly as faster, sharper high-frequency tension waves pulse along the body and the four clawed feet flex tensely in mid-air. Only subtle, crisp blue-white micro-sparks trace the horns and dorsal ridge without ever obscuring the silhouette or floor shadow. Seamless loop.
```

---

### 2.10 `Atk_ComboRush` —— 狂暴连扑（P2 狂暴下 P 层）

- **所属层级与循环**：P2 狂暴下 P 层 · 高速二连突进攻击
- **建议时长与机位**：3 秒 · 固定 3/4 斜侧大景深全景
- **生物力学节拍**：（0.0–0.4s）急缩蓄势 → （0.4–1.2s）第一段压头前扑伴随双前爪猛烈交替探抓撕咬 → （1.2–1.7s）腰身凌空拧转折返升起 → （1.7–2.5s）衔接第二段更狠的二次俯冲扑杀 → （2.5–3.0s）刹车停稳。

**中文视频提示词**：
```text
固定三脚架3/4斜侧大景深全景镜头，确保全套连招都在画框内完成，无切镜。中性深灰3D网格地面上方，狂暴状态的无翼四爪青碧中国龙发动疾风骤雨般的空中连续二段扑杀。先骤然缩颈，第一拍压低龙头朝右前方凶猛扑冲，同时左前爪与右前爪连续探出抓击配以张口撕咬；一击不待停歇，腰躯在半空狂野拧转借尾部甩出二段加速，紧接第二拍以更迅疾角度再次折返前扑撕咬抓拍，随后急停抬头稳住重心。两段扑击节拍分明、动作暴力迅猛、四爪发力清楚，无运动鬼影。
```

**English Video Prompt**:
```text
Static tripod 3/4 oblique wide shot framing the entire combo within safe margins, no cuts. Above the neutral dark-gray 3D grid studio floor, the enraged wingless four-clawed jade-teal Chinese dragon unleashes a ferocious two-hit aerial combo rush. After a brief coiled dip, it surges forward on beat one with head low, snapping its jaws while its forelimbs slash forward in rapid alternation. Without returning to neutral, the spine twists violently mid-air using the whip tail for momentum, snapping immediately into a faster, sharper second lunging bite and claw swipe before braking upright. Crisp double-impact cadence, sharp limb readability, zero motion blur ghosting.
```

---

### 2.11 `Atk_LightningCast` —— 悬空落雷（P2 狂暴下 P 层）

- **所属层级与循环**：P2 狂暴下 P 层 · 法术吟唱施法
- **建议时长与机位**：3.5 秒 · 固定高景深直立全景（预留上方高空高度）
- **生物力学节拍**：（0.0–0.9s）尾部向下盘稳作势、头颈与前躯垂直高高拉起呈直立盘云威严态 → （0.9–2.4s）四肢自然悬垂微微张开，仰首向天张口怒啸引雷，随两次重音头部短促下顿点放落雷 → （2.4–3.5s）法术收束缓落回狂暴悬停。

**中文视频提示词**：
```text
固定三脚架高景深全景镜头，上下视野充足，无切镜。中性深灰3D网格地面上方，无翼四爪青碧中国龙悬空直立施展引雷法术。长尾在下方盘曲维持垂直悬停支点，前半躯干如神柱般高高昂起挺立于半空，四条龙肢在身侧微张自然悬垂、锐利四爪微微勾起；龙头仰望正上方高空骤然张大巨口发出无声震啸引动天象，施法中段头颈伴随两次威严的下顿发力动作似将两道天雷精准砸向地面，龙角上方仅闪现两束极纤细清透的蓝白细雷丝保持体表与四肢轮廓绝对清晰不被光效吞没，随后缓步沉肩回位。
```

**English Video Prompt**:
```text
Static tripod tall wide shot with ample vertical headroom, no cuts. Above the neutral dark-gray 3D grid studio floor, the wingless four-clawed jade-teal Chinese dragon rises into an imposing vertical hovering stance to cast sky lightning. Its long tail coils downward as an aerial counterbalance while the upper torso ascends nearly upright, four muscular limbs hanging slightly open with talons poised. Tilting its antlered head skyward, jaws open wide in a commanding channel, pulsing twice with crisp downward head nods to trigger two strike beats; only razor-thin, translucent blue-white lightning arcs flicker near the antlers so the scales, limbs, and grid shadow stay 100% legible before easing back down.
```

---

### 2.12 `Atk_DragonSpin` —— 龙电旋（P2 狂暴下 P 层）

- **所属层级与循环**：P2 狂暴下 P 层 · 全场大回旋横扫
- **建议时长与机位**：3.5 秒 · 固定高俯视大广角全景（充分看清圆规状大半径回旋）
- **生物力学节拍**：（0.0–1.0s）向上翻腾并紧缩身体盘卷成蓄力螺旋 → （1.0–2.4s）陡然向水平面舒展全长躯干，以腰腹中心为圆心如圆规般贴地高速大半径整圈回旋扫荡 → （2.4–3.5s）旋速渐缓由外向内盘回悬停姿态。

**中文视频提示词**：
```text
固定三脚架高俯视大全景镜头，画面四周保留充足回旋空间，无切镜。中性深灰3D网格地面上方，无翼四爪青碧中国龙施展全身大回旋绝技。起手时龙躯率先向上翻卷收拢成紧凑螺旋积蓄旋转角动量；下一瞬身体陡然向外彻底展开拉直成优雅弧线，以腹部核心为圆轴贴近网格地面上方进行整整一圈以上的高速水平「圆规式」大回旋横扫，龙头与龙尾在圆周两端同步划出凌厉的破风轨迹，背鳍随高速旋转微亮而不糊帧，旋毕顺势向上收拢尾迹缓缓减速定住。旋转轴心稳定清晰、无穿地无糊化。
```

**English Video Prompt**:
```text
Static tripod high-overhead wide shot with generous margin on all sides, zero cuts. Above the neutral dark-gray 3D grid studio floor, the wingless four-clawed jade-teal Chinese dragon performs a full-body compass spin sweep. It begins by pitching upward and coiling tightly into a compact spiral to build rotational torque, then suddenly unfurls horizontally just above the grid floor, sweeping its entire extended length like a giant compass needle around its core axis through more than a full 360-degree high-speed horizontal spin. Head and tail whip cleanly along opposite arcs of the circle with crisp silhouette clarity and zero motion smear, before smoothly spiraling upward to brake.
```

---

## 第 3 节：15 个状态过渡动作 · 视频生成 AI 提示词

> **使用提示**：本节对应 `plan_ac_v3_transitions.md` 全部 15 段核心状态过渡。
> - **首尾帧工作流强烈推荐**：若使用支持 **Start Frame + End Frame（首尾帧生成）** 的模型（如可灵、海螺、即梦、Vidu、Runway），可将【第 2 节各状态成片】的典型出口帧作为 **Start Frame**、目标状态的起始帧作为 **End Frame**，再配合下列对应提示词生成 1–2 秒纯过渡片段；
> - 若仅用单图 I2V，可上传【Start Pose】截帧作为起始图并执行提示词。

### 一、跨层转场（3 个）

#### 3.1 `Trans_Takeoff` —— 蓄力腾空（地面 → 空中）
- **连线**：`Ground_Pressure / P2_Enrage` → `P1_Air (Idle_Air)`
- **起止姿态锚点**：贴地四爪抓地盘踞 → 空中 S 形舒展悬停
- **建议时长与机位**：1.5–2 秒 · 固定 3/4 高景深全景

**中文视频提示词**：
```text
固定三脚架3/4高景深全景镜头，无切镜。中性深灰3D网格地面上，无翼四爪青碧中国龙从贴地盘踞姿态蓄力腾空升起。起始四爪稳抓网格地面、胸躯微沉蓄力，随后四肢猛然蹬离地面，龙头高昂指向斜上方天际，强壮的波浪形扭动从肩颈一路传至长尾向上螺旋推送，整条龙身在地面投影不断变小变淡的参照下顺滑拔地而起、盘旋爬升至高空，四肢收拢转为轻盈悬空S形盘旋待机姿态。腾空高度变化明确、脊柱升力流畅自然。
```

**English Video Prompt**:
```text
Static tripod 3/4 tall wide shot, zero camera cuts. Starting coiled on the neutral dark-gray 3D grid studio floor, the wingless four-clawed jade-teal Chinese dragon launches smoothly into aerial flight. Its four clawed feet push powerfully off the grid as the head tilts skyward and a rising helical wave surges down the spine into the tail. The entire dragon ascends cleanly upward while its shadow shrinks softly below, tucking its limbs smoothly into a buoyant hovering S-curve idle stance in mid-air. Clear elevation gain and continuous spine lift.
```

---

#### 3.2 `Trans_DiveLand` —— 俯冲落地（空中 → 地面）
- **连线**：`P1_Air / P2_Enrage` → `Ground_Pressure (Idle_Ground)`
- **起止姿态锚点**：空中高处 S 形盘旋 → 四爪稳扣网格地面盘踞
- **建议时长与机位**：1.5–2 秒 · 固定 3/4 高景深全景

**中文视频提示词**：
```text
固定三脚架3/4高景深全景镜头，无切镜。中性深灰3D网格地面高空处，无翼四爪青碧中国龙从高空悬停转为俯冲落位地面。先在高空干脆利落地折返调头压低龙头，斜向急速俯冲逼近深灰网格地面；临近地面半米时头颈骤然上昂拉出空气制动缓冲，四条短肢同时前探伸展、十六只锐利龙爪精准踩落网格地面踩实承重，腹部沉稳悬停贴地而不触穿，长尾顺势在地面后方盘展停定，稳稳落入贴地盘踞戒备姿态。清晰展现俯冲加速、近地拉起缓冲与四爪落位三段力学。
```

**English Video Prompt**:
```text
Static tripod 3/4 tall wide shot, zero cuts. Starting from high hovering above the neutral dark-gray 3D grid studio floor, the wingless four-clawed jade-teal Chinese dragon performs a decisive dive-and-land transition. It pivots in mid-air, tucks its head sharply downward in a fast diagonal dive toward the grid, then pulls its head and chest abruptly upward just above the floor to brake descent. All four muscular legs reach down cleanly, sixteen talons planting firmly onto the grid to absorb the weight as the long tail sweeps neatly into a coiled grounded alert stance without belly clipping.
```

---

#### 3.3 `Trans_Phase2Roar` —— 下 P 狂暴咆哮（进入 P2 狂暴层）
- **连线**：`P1_Air / Ground_Pressure` → `P2_Enrage (Idle_Enrage)`
- **起止姿态锚点**：常规盘身姿态 → 仰天聚雷长啸 → 紧绷狂暴盘身待机
- **建议时长与机位**：2–2.5 秒 · 固定 3/4 中全景（不切特写）

**中文视频提示词**：
```text
固定三脚架3/4中全景镜头，无切镜不变焦。中性深灰3D网格地面上方，无翼四爪青碧中国龙爆发进入二阶段狂暴转场。先收紧全身盘曲下压积蓄气息，紧接着胸腔猛烈鼓胀、背脊锯齿骨棘竖张，龙头骤然高高仰向正上方天空张开最大巨口发出极具压迫感的震天长啸，长须向后狂舞，四爪凌空怒张；伴随长啸收束，龙角与背脊闪过微弱细碎的蓝白电弧，躯干迅速向下压紧定型为充满杀气的紧绷狂暴悬空盘身姿态。动作极具仪式感与张力，全身轮廓始终清晰。
```

**English Video Prompt**:
```text
Static tripod 3/4 wide shot, zero cuts or zoom. Above the neutral dark-gray 3D grid studio floor, the wingless four-clawed jade-teal Chinese dragon triggers its Phase-2 enrage transformation roar. It first compresses into a tight tense coil, then violently expands its chest and bristles every serrated dorsal spine while snapping its head straight skyward with jaws wide open in a mighty primal roar, whiskers whipping backward and all four clawed feet flexing outward. As the roar subsides, faint crisp blue-white micro-sparks crackle briefly along the antlers and spine before snapping down into the tight, aggressive Phase-2 hovering alert coil.
```

---

### 二、P1 空中层同层过渡（5 个）

#### 3.4 `Trans_AirToApproach` —— 空中盘旋 → 游走接近
- **起止姿态锚点**：高空舒缓 S 形悬停 → 低空压头高速蛇行前游
- **建议时长与机位**：1–1.2 秒 · 固定 3/4 侧俯视全景

**中文视频提示词**：
```text
固定三脚架3/4侧俯视全景镜头，无切镜。无翼四爪青碧中国龙在中性深灰3D网格地面上方完成由静态盘旋向高速游走接近的顺滑起步。先略微降低悬空高度并解开过弯的盘曲弧度，龙头迅速下压对准前方目标、颈部拉直进入进攻航线，同时四肢向后贴合躯干，后半身与龙尾瞬间加大左右摆幅蹬出第一波强劲蛇行推动波浪，流畅切入高速掠空游走状态。
```

**English Video Prompt**:
```text
Static tripod 3/4 side-elevated wide shot, no cuts. Above the neutral dark-gray 3D grid studio floor, the wingless four-clawed jade-teal Chinese dragon transitions smoothly from calm hovering idle into aggressive gliding approach. It lowers its altitude slightly, uncoils its loose figure-eight curve, drops and aligns its head straight forward like a hunter locking on, tucks its four limbs sleekly backward, and whips its tail into strong high-frequency lateral S-waves to launch into rapid forward gliding.
```

---

#### 3.5 `Trans_ApproachToAir` —— 游走接近 → 空中盘旋
- **起止姿态锚点**：低空高频直线蛇游 → 高空减速拉起优雅盘旋
- **建议时长与机位**：1–1.2 秒 · 固定 3/4 侧俯视全景

**中文视频提示词**：
```text
固定三脚架3/4侧俯视全景镜头，无切镜。无翼四爪青碧中国龙从高速低空前游平滑刹车拉回高空盘旋。龙首从低冲姿态缓缓昂起向上抬升高度，躯干停止剧烈的高频推进摆尾并借助余速横向弯折展开成宽阔的S形弧线，四肢重新从紧贴体侧的状态微松伸出维持浮空平衡，整体节奏由迅猛骤转为从容平稳，毫无顿挫地回到高空悬停盘旋待机。
```

**English Video Prompt**:
```text
Static tripod 3/4 side-elevated wide shot, no cuts. Above the neutral dark-gray 3D grid studio floor, the wingless four-clawed jade-teal Chinese dragon decelerates smoothly from fast low-altitude gliding back into calm hovering idle. Its head lifts gracefully upward to gain slight altitude as the rapid propulsive tail thrashing slows and widens into an open, relaxed horizontal S-curve. All four short limbs un-tuck gently to balance weight, easing smoothly back into steady figure-eight hovering.
```

---

#### 3.6 `Trans_Coil` —— 空中盘旋 → 怒冲扑咬（盘颈「2」字蓄势）
- **起止姿态锚点**：高空舒展 S 形待机 → 上半身弯折「2」字蓄势待发
- **建议时长与机位**：1–1.2 秒 · 固定 3/4 斜侧全景

**中文视频提示词**：
```text
固定三脚架3/4斜侧全景镜头，无切镜。中性深灰3D网格地面上方，无翼四爪青碧中国龙从高空悠然盘旋骤然转入扑咬蓄力起手。龙头急速向后撤缩回护胸前，颈部与上胸段紧绷弯折成一个极其明显的立体「2」字形弹簧蓄力曲线，眼神锐利死锁斜下方，四爪紧缩贴近胸腹、长尾微屈稳住后方支点，全身如同拉满弦的弓箭蓄满向前弹射扑咬的爆发势能。
```

**English Video Prompt**:
```text
Static tripod 3/4 oblique wide shot, no cuts. Above the neutral dark-gray 3D grid studio floor, the wingless four-clawed jade-teal Chinese dragon snaps from calm aerial hovering into a coiled lunge windup. It pulls its head sharply backward toward its chest, bending the neck and upper spine into a tight, dramatic "2"-shaped coiled spring posture while eyes lock forward and down. All four limbs tuck tightly inward and the tail curves behind as an anchor, storing maximum elastic potential right before launching a bite lunge.
```

---

#### 3.7 `Trans_AirFlipPrep` —— 游走接近 → 高位摆尾（翻卷蓄尾）
- **起止姿态锚点**：低空前游姿态 → 空中前翻卷起、高举长尾至顶峰
- **建议时长与机位**：1–1.2 秒 · 固定高景深全景

**中文视频提示词**：
```text
固定三脚架高景深全景镜头，上下留足余量，无切镜。中性深灰3D网格地面上方，疾速低空前游的无翼四爪青碧中国龙突然凌空急刹翻卷蓄招。龙首率先压低回扣向腹部收拢，腰背强力向上弓翻滚动，借前游惯性将原本拖在身后的整条细长龙尾如长弓反拉般高高甩举过头顶正上方制高点，整个身体在半空完成干脆利落的蓄力翻卷，准备下一拍重锤下劈摆尾。
```

**English Video Prompt**:
```text
Static tripod tall wide shot with vertical headroom, no cuts. Above the neutral dark-gray 3D grid studio floor, the fast-gliding wingless four-clawed jade-teal Chinese dragon abruptly brakes and pitches into an aerial tail-whip windup. Its head dips down toward the belly while the upper spine arches and rolls upward, converting forward glide momentum to catapult the long tail high over its own head to the peak strike apex, fully cocked for an overhead slam.
```

---

#### 3.8 `Trans_BiteRecover` —— 怒冲扑咬 → 空中盘旋（咬后拉回）
- **起止姿态锚点**：前扑合咬末段前倾姿态 → 抬头甩尾盘回高空悬停
- **建议时长与机位**：1–1.2 秒 · 固定 3/4 斜侧全景

**中文视频提示词**：
```text
固定三脚架3/4斜侧全景镜头，无切镜。中性深灰3D网格地面上方，刚刚完成猛烈前扑合咬的无翼四爪青碧中国龙顺势收招回位。合紧龙口后头颈划出一道向斜上方扬起的饱满弧线，趁势拔高身位卸去前冲余威；同时后躯与龙尾向斜后方大幅度顺畅摆正拉长，重新铺展成高空平稳呼吸的优雅S形盘旋待机姿态，全程衔接自然无突然弹回。
```

**English Video Prompt**:
```text
Static tripod 3/4 oblique wide shot, no cuts. Above the neutral dark-gray 3D grid studio floor, the wingless four-clawed jade-teal Chinese dragon smoothly recovers from an aggressive lunging bite back into aerial hovering. Closing its jaws, it sweeps its head upward along a clean rising arc to bleed off forward momentum and regain altitude, while the torso and tail uncoil backward into a balanced, serene S-curve hovering idle without any stiff snapping.
```

---

### 三、地面压迫与破防层同层过渡（4 个）

#### 3.9 `Trans_SweepPrep` —— 贴地盘踞 → 贴地横扫（扭身蓄扫）
- **起止姿态锚点**：平稳贴地盘踞 → 反向极限拧转蓄满扫尾扭矩
- **建议时长与机位**：1 秒 · 固定高俯视大全景

**中文视频提示词**：
```text
固定三脚架高俯视大全景镜头，无切镜。中性深灰3D网格地面上，原本平稳贴地盘踞的无翼四爪青碧中国龙骤然发力进入横扫蓄势。前肢死死踩实网格地面作为扭转支点，龙头微微压低并向右侧甩转牵引肩背，同时后腰与修长龙尾贴着地面迅速向左侧大弧度反向盘绕收紧，将整条脊柱像拧紧的发条一样攒满横向抽扫爆发力。
```

**English Video Prompt**:
```text
Static tripod high-overhead wide shot, no cuts. On the neutral dark-gray 3D grid studio floor, the coiled grounded wingless four-clawed jade-teal Chinese dragon winds up sharply for a tail sweep. Its forelimbs lock firmly onto the grid as a pivot while the head dips and twists right, and the hindquarters and long tail coil deeply to the opposite side just above the floor, winding the spine like a torsion spring ready to unleash a wide sweep.
```

---

#### 3.10 `Trans_SweepToPant` —— 贴地横扫 → 喘息破绽（卸力俯身）
- **起止姿态锚点**：横扫末段收尾姿态 → 前肢支撑伏地喘息破绽
- **建议时长与机位**：1–1.2 秒 · 固定 3/4 侧前全景

**中文视频提示词**：
```text
固定三脚架3/4侧前全景镜头，无切镜。中性深灰3D网格地面上，大范围横扫刚刚收住势头的无翼四爪青碧中国龙迅速显露力竭疲态。长尾在横扫终点惯性滑落滞留在地面不再抬起，紧绷的脊柱与肩背肉眼可见地泄力下沉，前肢略微屈膝向前撑稳重心，原本高昂的龙头无力垂落至接近地面处张口喘气，平滑切入暴露破绽的剧烈喘息状态。
```

**English Video Prompt**:
```text
Static tripod 3/4 front-side wide shot, no cuts. On the neutral dark-gray 3D grid studio floor, the wingless four-clawed jade-teal Chinese dragon loses tension right at the end of a sweeping tail slash and collapses into exhaustion. The extended tail settles limp and heavy onto the floor at the end of its arc, the taut spine visibly sags downward, the forelimbs bend slightly to bear slumped weight, and the heavy head drops low near the grid with parting jaws into labored panting.
```

---

#### 3.11 `Trans_StaggerBreak` —— 喘息破绽 → 破防倒地（受创失衡）
- **起止姿态锚点**：低头撑地喘息 → 受创后仰打滑失衡侧倒
- **建议时长与机位**：1 秒 · 固定 3/4 俯视全景

**中文视频提示词**：
```text
固定三脚架3/4俯视全景镜头，无切镜。中性深灰3D网格地面上，低头剧烈喘息的无翼四爪青碧中国龙胸前宛如遭到无形重击般猛然触发破防失衡。前躯先骤然向后上方抽搐仰起、龙口大张露出痛苦神情，随即支撑地面的前爪在网格上明显向一侧打滑失去抓地力，整条重心失控向左前方歪斜剧烈倾倒翻身，即将以躯干侧面重重砸向地面。
```

**English Video Prompt**:
```text
Static tripod 3/4 elevated wide shot, no cuts. On the neutral dark-gray 3D grid studio floor, the panting wingless four-clawed jade-teal Chinese dragon reels from an unseen heavy blow and loses balance into a stagger break. Its upper chest jerks backward in shock with jaws snapping open, followed immediately by the bracing forelimbs slipping sideways off the grid floor. All posture control collapses as the long body tilts violently sideways and begins crashing down toward the floor.
```

---

#### 3.12 `Trans_RecoverStand` —— 破防倒地 → 贴地盘踞（撑地重整）
- **起止姿态锚点**：翻腹侧倒地面硬直 → 翻正躯干撑地甩头恢复盘踞
- **建议时长与机位**：1.2–1.5 秒 · 固定 3/4 俯视全景

**中文视频提示词**：
```text
固定三脚架3/4俯视全景镜头，无切镜。中性深灰3D网格地面上，侧倒翻出象牙白腹甲的无翼四爪青碧中国龙重新挣扎站起恢复戒备。四条短肢迅速曲回地面，十六只龙爪奋力扒抓网格借力将侧翻的腰腹翻正回扣；紧接着前肢发力把胸肩节节撑离地面，低垂的龙头猛烈左右甩动两下似在抖落眩晕感，随后高高昂首收紧长尾重新摆出威严稳固的贴地盘踞待机架势。
```

**English Video Prompt**:
```text
Static tripod 3/4 elevated wide shot, no cuts. On the neutral dark-gray 3D grid studio floor, the side-fallen wingless four-clawed jade-teal Chinese dragon pushes itself back up to recover stance. Pulling all four clawed feet beneath itself, it grips the grid and rolls its ivory belly back downward, then presses strongly off its forelimbs to lift its chest spine by spine. The dragon violently shakes its antlered head side to side to clear the stun before raising its gaze and coiling its tail firmly back into grounded alert stance.
```

---

### 四、P2 狂暴下 P 层同层过渡（3 个）

#### 3.13 `Trans_EnrageLungePrep` —— 雷势盘身 → 狂暴连扑（低伏蓄雷突进）
- **起止姿态锚点**：狂暴高压悬空盘身 → 低伏凶猛突进起势
- **建议时长与机位**：1 秒 · 固定 3/4 斜侧全景

**中文视频提示词**：
```text
固定三脚架3/4斜侧全景镜头，无切镜。中性深灰3D网格地面上方，处于二阶段高压戒备的无翼四爪青碧中国龙骤然压低重心转入狂暴连扑起手。悬空盘曲的龙躯瞬间下沉紧缩成低伏捕食贴地弧线，双前爪张开微向前探扣准备随时挥抓，肩背弓起紧绷、龙头压低对准目标低吼张颌，整条龙身如压缩至极限的狂暴弹簧即将向前连续猛扑。
```

**English Video Prompt**:
```text
Static tripod 3/4 oblique wide shot, no cuts. Above the neutral dark-gray 3D grid studio floor, the enraged wingless four-clawed jade-teal Chinese dragon drops suddenly from its high-tension hovering idle into a fierce combo-rush crouch. Its body compresses low over the grid in a predatory pounce arc while both forelimbs spread slightly forward with talons flexed, shoulders hunched taut and head lowered with bared fangs, poised on a hair trigger for rapid double lunges.
```

---

#### 3.14 `Trans_CastRise` —— 雷势盘身 → 悬空落雷（盘升昂首起势）
- **起止姿态锚点**：狂暴横向悬空盘身 → 垂直拉升昂首悬垂引雷起手
- **建议时长与机位**：1.2 秒 · 固定高景深全景

**中文视频提示词**：
```text
固定三脚架高景深全景镜头，预留充足顶部空间，无切镜。中性深灰3D网格地面上方，狂暴悬空盘身的无翼四爪青碧中国龙迅速向上盘升准备施法。细长龙尾顺势向下方盘卷一圈稳固低位浮空重心，腰腹与前半身则垂直向上大幅拔高拉起，四肢脱离紧凑状态在身侧自然微张悬垂，龙头高高昂起望向天空即将引动天雷，轮廓锐利无光雾干扰。
```

**English Video Prompt**:
```text
Static tripod tall wide shot with ample headroom, no cuts. Above the neutral dark-gray 3D grid studio floor, the enraged wingless four-clawed jade-teal Chinese dragon rises swiftly from its horizontal hovering idle into a vertical spellcasting posture. Its long tail spirals downward as an aerial anchor while the torso and chest ascend smoothly upright. All four limbs relax outward into poised suspended readiness and the head tilts high toward the sky, cleanly framed for lightning invocation.
```

---

#### 3.15 `Trans_SpinCoil` —— 雷势盘身 → 龙电旋（腾空收卷起旋）
- **起止姿态锚点**：狂暴悬空盘身 → 腾空向内紧缩螺旋积蓄旋转势能
- **建议时长与机位**：1 秒 · 固定高俯视大全景

**中文视频提示词**：
```text
固定三脚架高俯视大全景镜头，无切镜。中性深灰3D网格地面上方，狂暴悬空戒备的无翼四爪青碧中国龙瞬间翻腾收拢启动大回旋前奏。龙首猛然向上带起翻滚弧度，同时长躯与龙尾以躯干中段为中心快速向内收卷盘成一个紧凑的空中螺旋球团，四肢紧贴内收减小转动惯量，明显呈现出向同一旋转方向拧转加速的起旋势能，即将向水平四周甩开全身大回旋。
```

**English Video Prompt**:
```text
Static tripod high-overhead wide shot, no cuts. Above the neutral dark-gray 3D grid studio floor, the enraged wingless four-clawed jade-teal Chinese dragon snaps inward into the windup spiral for its full-body spin attack. Its head whips upward into a tight roll while torso and tail pull rapidly inward into a compact helical coil around the core, limbs tucked sleekly close to reduce inertia and visibly twisting into rapid angular acceleration just before whipping outward horizontally.
```

---

## 第 4 节：全量动作速查索引表（3 底图 + 27 视频动作）

| 序号 | 资源 / 状态 ID | 中文名称 | 所属分类 / 层级 | 建议视频 AI 模式 | 固定机位建议 |
| :---: | :--- | :--- | :--- | :--- | :--- |
| T1 | `Base_Studio_S` | 动作参考基准首帧 | 主体底图 · T2I | 文生图（I2V 万能底图） | 3/4 俯视全景 |
| T2 | `Sheet_Turnaround` | 角色多视角设定表 | 主体底图 · T2I | 文生图（锁主体库用） | 正/侧/3-4 三视图 |
| T3 | `Concept_Detail` | 高质感概念展示图 | 主体底图 · T2I | 文生图（材质口腔参考） | 3/4 写实全景 |
| 01 | `Idle_Air` | 空中盘旋 | 核心状态 · P1 空中 | 单图 I2V（循环） | 3/4 俯视全景 |
| 02 | `Move_Approach` | 游走接近 | 核心状态 · P1 空中 | 单图 I2V（循环） | 3/4 侧俯视全景 |
| 03 | `Atk_Bite` | 怒冲扑咬 | 核心状态 · P1 空中 | 单图 I2V | 3/4 斜侧全景 |
| 04 | `Atk_TailWhip_Air` | 高位摆尾 | 核心状态 · P1 空中 | 单图 I2V | 高景深全景 |
| 05 | `Idle_Ground` | 贴地盘踞 | 核心状态 · 地面层 | 单图 I2V（循环） | 3/4 俯视全景 |
| 06 | `Atk_TailSweep` | 贴地横扫 | 核心状态 · 地面层 | 单图 I2V | 高俯视大全景 |
| 07 | `Recovery_Pant` | 喘息破绽 | 核心状态 · 地面层 | 单图 I2V | 3/4 侧前全景 |
| 08 | `Stagger_Down` | 破防倒地 | 核心状态 · 地面层 | 单图 I2V | 3/4 俯视全景 |
| 09 | `Idle_Enrage` | 雷势盘身 | 核心状态 · P2 狂暴 | 单图 I2V（循环） | 3/4 俯视全景 |
| 10 | `Atk_ComboRush` | 狂暴连扑 | 核心状态 · P2 狂暴 | 单图 I2V | 3/4 斜侧大景深 |
| 11 | `Atk_LightningCast` | 悬空落雷 | 核心状态 · P2 狂暴 | 单图 I2V | 高景深直立全景 |
| 12 | `Atk_DragonSpin` | 龙电旋 | 核心状态 · P2 狂暴 | 单图 I2V | 高俯视大全景 |
| 13 | `Trans_Takeoff` | 蓄力腾空 | 过渡 · 跨层转场 | 首尾帧控制（优先） | 3/4 高景深全景 |
| 14 | `Trans_DiveLand` | 俯冲落地 | 过渡 · 跨层转场 | 首尾帧控制（优先） | 3/4 高景深全景 |
| 15 | `Trans_Phase2Roar` | 下 P 狂暴咆哮 | 过渡 · 跨层转场 | 首尾帧控制（优先） | 3/4 中全景 |
| 16 | `Trans_AirToApproach` | 空中盘旋 → 游走接近 | 过渡 · P1 空中 | 首尾帧控制（优先） | 3/4 侧俯视全景 |
| 17 | `Trans_ApproachToAir` | 游走接近 → 空中盘旋 | 过渡 · P1 空中 | 首尾帧控制（优先） | 3/4 侧俯视全景 |
| 18 | `Trans_Coil` | 盘颈「2」字蓄势 | 过渡 · P1 空中 | 首尾帧控制（优先） | 3/4 斜侧全景 |
| 19 | `Trans_AirFlipPrep` | 空中翻卷蓄尾 | 过渡 · P1 空中 | 首尾帧控制（优先） | 高景深全景 |
| 20 | `Trans_BiteRecover` | 扑咬后抬头盘回 | 过渡 · P1 空中 | 首尾帧控制（优先） | 3/4 斜侧全景 |
| 21 | `Trans_SweepPrep` | 贴地扭身蓄扫 | 过渡 · 地面层 | 首尾帧控制（优先） | 高俯视大全景 |
| 22 | `Trans_SweepToPant` | 横扫卸力俯身 | 过渡 · 地面层 | 首尾帧控制（优先） | 3/4 侧前全景 |
| 23 | `Trans_StaggerBreak` | 受创失衡侧倒 | 过渡 · 地面层 | 首尾帧控制（优先） | 3/4 俯视全景 |
| 24 | `Trans_RecoverStand` | 撑地甩头重整 | 过渡 · 地面层 | 首尾帧控制（优先） | 3/4 俯视全景 |
| 25 | `Trans_EnrageLungePrep` | 低伏蓄雷突进 | 过渡 · P2 狂暴 | 首尾帧控制（优先） | 3/4 斜侧全景 |
| 26 | `Trans_CastRise` | 盘升昂首起势 | 过渡 · P2 狂暴 | 首尾帧控制（优先） | 高景深全景 |
| 27 | `Trans_SpinCoil` | 腾空收卷起旋 | 过渡 · P2 狂暴 | 首尾帧控制（优先） | 高俯视大全景 |
