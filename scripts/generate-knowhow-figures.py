"""Draw the bundled WorkSpace engineering figures with Pillow."""
import argparse
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / 'apps' / 'atlas' / 'assets'
BG, PANEL, INK = '#f7f4ec', '#fffcf7', '#213c33'
TEAL, RUST, MUTED, LINE = '#337365', '#a05335', '#50675c', '#ccd9cf'
SAGE, SAND = '#dfebe1', '#f3e2d4'
W, H = 1280, 620


class Plate:
    def __init__(self, index, title, font_path, bold_path):
        self.image = Image.new('RGB', (W, H), BG)
        self.draw = ImageDraw.Draw(self.image)
        self.font_path = font_path
        self.bold_path = bold_path
        self.fonts = {}
        self.box((22, 22, W - 22, H - 22), fill=PANEL, radius=22)
        self.draw.rectangle((22, 76, W - 22, 80), fill=TEAL)
        self.text((44, 48), f'{index:02d}', 26, fill=RUST, anchor='lm', bold=True)
        self.text((101, 48), title, 33, anchor='lm', bold=True)
        self.text((W - 44, H - 46), 'WORKSPACE  /  教学图解', 17, fill=MUTED, anchor='rm')

    def text(self, point, label, size=25, *, fill=INK, anchor='mm', bold=False):
        key = (size, bold)
        if key not in self.fonts:
            self.fonts[key] = ImageFont.truetype(
                str(self.bold_path if bold else self.font_path), size
            )
        self.draw.text(point, label, font=self.fonts[key], fill=fill, anchor=anchor)

    def box(self, bounds, *, fill=SAGE, radius=14):
        self.draw.rounded_rectangle(bounds, radius, fill=fill, outline=LINE, width=2)

    def line(self, points, color=TEAL, width=4):
        self.draw.line(points, fill=color, width=width, joint='curve')

    def arrow(self, start, end, color=TEAL, width=4):
        self.line([start, end], color, width)
        theta = math.atan2(end[1] - start[1], end[0] - start[0])
        tip = [
            end,
            (end[0] - 13 * math.cos(theta - 0.55), end[1] - 13 * math.sin(theta - 0.55)),
            (end[0] - 13 * math.cos(theta + 0.55), end[1] - 13 * math.sin(theta + 0.55)),
        ]
        self.draw.polygon(tip, fill=color)

    def node(self, x, y, w, h, title, detail='', *, fill=SAGE):
        self.box((x, y, x + w, y + h), fill=fill)
        self.text((x + w / 2, y + h / 2 - (14 if detail else 0)), title, 24, bold=True)
        if detail:
            self.text((x + w / 2, y + h / 2 + 19), detail, 18, fill=MUTED)

    def axis(self, bounds, ymin, ymax, xlabel, ylabel, ticks=()):
        x0, y0, x1, y1 = bounds

        def point(x, y):
            return x0 + x * (x1 - x0), y1 - (y - ymin) / (ymax - ymin) * (y1 - y0)

        for tick in ticks:
            _, py = point(0, tick)
            self.line([(x0, py), (x1, py)], LINE, 2)
            self.text((x0 - 8, py), f'{tick:g}', 15, fill=MUTED, anchor='rm')
        self.arrow((x0, y1), (x1 + 8, y1))
        self.arrow((x0, y1), (x0, y0 - 8))
        self.text((x1, y1 + 26), xlabel, 19, anchor='rm')
        self.text((x0 + 10, y0 - 30), ylabel, 22, anchor='lm', bold=True)
        return point

    def curve(self, transform, function, color=RUST):
        self.line([transform(i / 160, function(i / 160)) for i in range(161)], color, 5)


def trajectory(p):
    curves = [
        ('位置 s', 0, 1, [0, .5, 1], lambda t: 10*t**3 - 15*t**4 + 6*t**5),
        ('速度 ds/dτ', 0, 2, [0, 1, 2], lambda t: 30*t**2*(1-t)**2),
        ('加速度 d²s/dτ²', -6, 6, [-6, 0, 6], lambda t: 60*t*(1-t)*(1-2*t)),
    ]
    for index, (label, lower, upper, ticks, f) in enumerate(curves):
        left = 92 + 411 * index
        point = p.axis((left, 170, left + 275, 437), lower, upper, '', label, ticks)
        p.curve(point, f, TEAL if index == 1 else RUST)
        p.text((left, 462), '0', 17)
        p.text((left + 137, 462), 'τ = t/T', 17)
        p.text((left + 275, 462), '1', 17)
    p.text((62, 530), '端点速度、加速度为零；实际导数还需按位移与时长换算。', 23, anchor='lm')


def feedback(p, nodes, measurement, explanation, feedback_node=0):
    for i, (title, detail) in enumerate(nodes):
        x = 52 + 302*i
        p.node(x, 192, 258, 107, title, detail, fill=SAGE if i % 2 == 0 else SAND)
        if i > 0:
            p.arrow((x - 43, 245), (x - 4, 245))
    target = 181 + 302*feedback_node
    p.line([(1087, 300), (1087, 410), (target, 410)], RUST)
    p.arrow((target, 410), (target, 306), RUST)
    center = (target + 1087) / 2
    p.box((center - 253, 379, center + 253, 440), fill=PANEL)
    p.text((center, 409), measurement, 23, fill=RUST, bold=True)
    p.text((65, 516), explanation, 23, anchor='lm')


def bearing(p):
    point = p.axis((130, 160, 890, 470), 0, 3.5, 'P/C', 'log₁₀ L10（百万转）', [0, 1, 2, 3])
    for power, color in [(3, RUST), (10/3, TEAL)]:
        p.curve(point, lambda t: -power*math.log10(.1 + .9*t), color)
    for ratio in [.1, .25, .5, .75, 1]:
        x, _ = point((ratio-.1)/.9, 0)
        p.text((x, 495), f'{ratio:g}', 16)
    p.node(930, 194, 268, 85, '滚子轴承', 'p = 10/3', fill=SAGE)
    p.node(930, 301, 268, 85, '球轴承', 'p = 3', fill=SAND)


def spring(p, x, y0, y1):
    p.line([(x, y0), *[(x + (-18 if i % 2 else 18), y0 + (y1-y0)*i/10)
                       for i in range(1, 10)], (x, y1)])


def suspension(p):
    p.node(126, 123, 500, 78, '车身质量 ms', '位移 zs')
    p.node(126, 318, 500, 78, '轮端质量 mu', '位移 zu', fill=SAND)
    spring(p, 268, 201, 318)
    p.text((225, 263), 'ks', 24)
    p.line([(484, 201), (484, 250)])
    p.line([(456, 250), (510, 250)])
    p.line([(456, 237), (456, 280), (510, 280), (510, 237)])
    p.line([(484, 280), (484, 318)])
    p.text((550, 263), 'cs', 24)
    spring(p, 377, 396, 494)
    p.text((435, 445), 'kt', 24)
    p.line([(119, 499), (632, 499)])
    p.text((377, 533), '路面位移 zr', 24)
    p.node(699, 150, 493, 99, '车身受力  −Fs', 'ms · as = −Fs')
    p.node(699, 272, 493, 99, '轮端受力  +Fs − Ft', 'mu · au = Fs − Ft', fill=SAND)
    p.text((946, 426), 'Fs 由悬架相对位移和速度决定', 21)
    p.text((946, 463), 'Ft 由轮胎相对路面的变形决定', 21)


def can_bus(p):
    p.line([(146, 185), (1135, 185)])
    p.line([(146, 250), (1135, 250)], RUST)
    for x in [146, 1135]:
        spring(p, x, 185, 250)
        p.text((x, 286), '120 Ω', 21)
    for x, name in [(385, '节点 A'), (640, '节点 B'), (895, '节点 C')]:
        p.line([(x, 152), (x, 185)])
        p.line([(x + 14, 152), (x + 14, 250)], RUST, 3)
        p.node(x - 77, 104, 154, 50, name)
    p.text((105, 185), 'H', 22)
    p.text((105, 250), 'L', 22, fill=RUST)
    p.text((165, 371), '发送端', 24)
    p.text((165, 473), '总线', 24)
    p.box((645, 324, 837, 521), fill=SAND, radius=8)
    p.text((740, 348), 'ACK 槽', 21, bold=True)
    p.line([(268, 393), (1150, 393)])
    p.line([(268, 490), (645, 490), (645, 442), (837, 442), (837, 490), (1150, 490)], RUST, 5)
    p.text((965, 451), '有节点正确接收 → 显性', 21)


def control(p):
    p.node(82, 186, 168, 92, '求差', 'e = r − y')
    p.node(306, 186, 168, 92, '控制器', 'C(s)')
    p.node(530, 186, 168, 92, '对象', 'G(s)', fill=SAND)
    p.arrow((31, 231), (76, 231))
    p.arrow((254, 231), (301, 231))
    p.arrow((478, 231), (525, 231))
    p.arrow((704, 231), (768, 231))
    p.line([(730, 231), (730, 390), (167, 390)], RUST)
    p.arrow((167, 390), (167, 286), RUST)
    p.text((441, 419), '测量反馈 y', 23, fill=RUST)
    p.node(805, 142, 390, 132, '相位裕度 PM', '在 |L| = 1 的频率读取')
    p.node(805, 310, 390, 132, '增益裕度 GM', '在相位 = −180° 的频率读取', fill=SAND)
    p.text((64, 516), '环路增益 L = C·G；有多个交越时结合 Nyquist 或闭环极点。', 22, anchor='lm')


def sequence(p, nodes, upper, lower):
    for i, (title, detail) in enumerate(nodes):
        x = 54 + i*302
        p.node(x, 231, 260, 120, title, detail, fill=SAGE if i % 2 == 0 else SAND)
        if i:
            p.arrow((x-42, 291), (x-5, 291))
    p.text((63, 157), upper, 24, anchor='lm', bold=True)
    p.text((63, 457), lower, 22, anchor='lm', fill=MUTED)


def beam(p):
    p.draw.rectangle((133, 162, 168, 337), fill=TEAL)
    p.draw.rectangle((168, 224, 751, 258), fill=SAGE, outline=TEAL, width=4)
    p.arrow((749, 146), (749, 217), RUST)
    p.text((749, 121), '端部载荷 F', 23, fill=RUST)
    p.text((153, 367), '固定端', 20)
    p.line([(169, 418), (750, 418)], LINE)
    p.line([(169, 493), (169, 418), (750, 418), (169, 493)], RUST)
    p.text((284, 490), '弯矩幅值 FL', 21, fill=RUST)
    p.text((542, 466), '沿梁长线性下降', 20)
    p.box((841, 155, 1178, 493), fill=SAGE)
    p.text((1010, 185), '截面弯曲应力', 24, bold=True)
    p.line([(908, 331), (1110, 331)], LINE)
    p.line([(1010, 235), (1010, 432)], INK)
    p.line([(1097, 235), (921, 432)], RUST, 5)
    p.text((1084, 270), '拉', 19)
    p.text((950, 407), '压', 19)


def tolerance(p):
    x0, x1 = 138, 1139
    x = lambda value: x0 + (value-19.3)/.9*(x1-x0)
    p.arrow((x0, 469), (x1, 469))
    for tick in [19.4, 19.6, 19.9, 20.1]:
        p.line([(x(tick), 150), (x(tick), 469)], LINE, 2)
        p.text((x(tick), 499), f'{tick:g}', 20)
    p.box((x(19.4), 224, x(19.6), 291), fill=SAND)
    p.text(((x(19.4)+x(19.6))/2, 258), '轴 d', 27, bold=True)
    p.box((x(19.9), 224, x(20.1), 291), fill=SAGE)
    p.text(((x(19.9)+x(20.1))/2, 258), '孔 D', 27, bold=True)
    for left, right, y, label in [(19.6, 19.9, 340, 'Smin = 0.3 mm'), (19.4, 20.1, 414, 'Smax = 0.7 mm')]:
        p.arrow((x(left), y), (x(right), y))
        p.arrow((x(right), y), (x(left), y))
        p.text(((x(left)+x(right))/2, y-20), label, 22, fill=RUST)
    p.text((1160, 498), 'mm', 19)


def otto(p):
    for i, (name, detail) in enumerate([
        ('进气', '0°–180°'), ('压缩', '180°–360°'),
        ('膨胀做功', '360°–540°'), ('排气', '540°–720°')
    ]):
        y = 121 + i*101
        p.node(64, y, 365, 74, name, detail, fill=SAGE if i % 2 == 0 else SAND)
        if i:
            p.arrow((246, y - 24), (246, y - 4))
    point = p.axis((590, 160, 1152, 485), 0, 1, '体积 V', '压力 p')
    gamma, ratio = 1.4, 5
    coord = lambda v, pressure: point((v-1)/4, pressure)
    compression = [(ratio - 4*i/100, .022*(ratio/(ratio-4*i/100))**gamma) for i in range(101)]
    expansion = [(1+4*i/100, .86/(1+4*i/100)**gamma) for i in range(101)]
    points = [*compression, *expansion, compression[0]]
    p.line([coord(v, q) for v, q in points], RUST, 5)
    for point_data, label, dx in [(compression[0], '1', 19), (compression[-1], '2', -24),
                                  (expansion[0], '3', 20), (expansion[-1], '4', 19)]:
        x, y = coord(*point_data)
        p.text((x + dx, y - 7), label, 19, bold=True)
    p.text((875, 529), '定容加热/放热；等熵压缩/膨胀', 20)


def mdp(p):
    p.node(104, 208, 330, 112, '智能体 π', '根据状态选择动作')
    p.node(835, 208, 330, 112, '环境', '执行转移并计算奖励', fill=SAND)
    p.arrow((441, 249), (828, 249))
    p.text((640, 215), '动作 a', 26, bold=True)
    p.arrow((828, 295), (441, 295), RUST)
    p.text((640, 330), '下一状态 s′、奖励 r', 23, fill=RUST)
    p.node(149, 423, 450, 91, '任务终止', '目标值 y = r', fill=SAND)
    p.node(674, 423, 450, 91, '外部截断', '通常仍用 r + γV(s′)')


def algorithms(p):
    columns = [(64, 259, '算法'), (326, 389, '动作空间 / 数据'), (720, 493, '验证重点')]
    for x, w, title in columns:
        p.node(x, 121, w, 56, title)
    rows = [
        ('DQN', '离散 / 经验回放', '离散动作数、目标网络'),
        ('PPO', '离散或连续 / 近期轨迹', '采样量、更新幅度'),
        ('SAC', '常用连续 / 经验回放', '动作缩放、熵温度'),
        ('模型方法', '取决于规划器或策略', '模型偏差、规划延迟'),
    ]
    for i, row in enumerate(rows):
        y = 186 + i*83
        for (x, w, _), text in zip(columns, row):
            p.node(x, y, w, 68, text, fill=PANEL if i % 2 else SAND)


def dma(p):
    p.node(68, 168, 253, 101, '外设', 'ADC / 串口等')
    p.node(512, 168, 253, 101, 'DMA', '宽度、计数、地址')
    p.node(956, 168, 253, 101, 'RAM 缓冲区', '半传输 / 完成')
    p.arrow((327, 218), (506, 218))
    p.arrow((771, 218), (950, 218))
    p.node(512, 411, 253, 101, 'NVIC', '挂起 / 优先级', fill=SAND)
    p.node(956, 411, 253, 101, 'CPU / ISR', '清标志、交接缓冲', fill=SAND)
    p.line([(194, 270), (194, 460), (505, 460)], RUST)
    p.arrow((471, 460), (505, 460), RUST)
    p.arrow((638, 273), (638, 405), RUST)
    p.arrow((771, 461), (950, 461), RUST)
    p.text((112, 342), '事件', 23, fill=RUST)
    p.text((423, 182), '数据', 22)


def rtos(p):
    x0, x1 = 225, 1182
    p.text((68, 133), '无优先级继承', 26, bold=True, anchor='lm')
    p.text((68, 351), '有优先级继承', 26, bold=True, anchor='lm')
    for y, segments in [(220, [(0, .22, 'L 持锁', SAGE), (.22, .67, 'M 抢占 L', SAND),
                              (.67, .81, 'L 释放', SAGE), (.81, 1, 'H 执行', SAND)]),
                        (439, [(0, .22, 'L 持锁', SAGE), (.22, .43, 'L 继承优先级', SAGE),
                               (.43, .64, 'H 执行', SAND), (.64, 1, 'M 执行', PANEL)])]:
        p.arrow((x0, y + 65), (x1, y + 65))
        for start, end, name, color in segments:
            p.node(x0 + (x1-x0)*start, y-46, (x1-x0)*(end-start)-4, 78, name, fill=color)
        p.text((x0-20, y+7), 'CPU', 23, anchor='rm')
        p.text((x1, y+87), '时间 →', 19, anchor='rm')
    p.text((436, 323), 'H 请求锁', 20, fill=RUST)


def pwm(p):
    x0, x1 = 181, 1180
    cycle = (x1-x0)/3
    p.text((81, 243), 'CNT', 23)
    p.text((81, 437), 'PWM', 23)
    p.line([(x0, 277), (x1, 277)], LINE, 2)
    p.text((132, 277), 'CCR', 21, fill=RUST)
    for index in range(3):
        start = x0+cycle*index
        p.line([(start, 322), (start+cycle, 193), (start+cycle, 322)], TEAL, 5)
        high_end = start+cycle*(322-277)/(322-193)
        p.line([(start, 474), (start, 408), (high_end, 408), (high_end, 474),
                (start+cycle, 474)], RUST, 5)
    p.text((671, 151), '向上计数 → 达到 ARR 后回卷', 27, bold=True)
    p.text((671, 527), 'CNT < CCR 时为有效电平；实际极性取决于输出配置。', 23)


def tf2_timeline(p):
    frames = [
        ('map', '全局定位参考'),
        ('odom', '局部连续参考'),
        ('base_link', '机体坐标'),
        ('camera_optical', '固定相机坐标'),
    ]
    for index, (name, detail) in enumerate(frames):
        x = 52 + 302 * index
        p.node(x, 132, 258, 92, name, detail, fill=SAND if index == 3 else SAGE)
        if index > 0:
            p.arrow((x - 43, 178), (x - 4, 178))
    p.text((786, 252), '随运动更新', 20, fill=MUTED)
    p.text((1085, 252), '固定外参', 20, fill=RUST)

    p.text((113, 322), '动态 TF 查询', 25, anchor='lm', bold=True)
    p.arrow((125, 430), (1160, 430))
    for x, top, label in [(278, 'TF 样本', '较早位姿'), (914, 'TF 样本', '较晚位姿')]:
        p.line([(x, 409), (x, 450)], TEAL)
        p.text((x, 381), top, 22, fill=TEAL, bold=True)
        p.text((x, 478), label, 20, fill=MUTED)
    p.line([(584, 396), (584, 453)], RUST, 5)
    p.text((584, 366), '采集时刻', 23, fill=RUST, bold=True)
    p.text((584, 478), '查询该时刻的位姿', 21, fill=RUST)
    p.text((1163, 458), '时间', 19, anchor='rm')


def bolt_preload(p):
    point = p.axis((135, 161, 882, 472), 0, 20, '', '轴力 / 夹紧力（kN）', [0, 5, 10, 15, 20])
    p.curve(point, lambda fraction: 14 + .2 * 12 * fraction, RUST)
    p.curve(point, lambda fraction: 14 - .8 * 12 * fraction, TEAL)
    for force in (0, 4, 8, 12):
        x, _ = point(force / 12, 0)
        p.text((x, 503), str(force), 19, fill=RUST if force == 8 else MUTED)
    p.text((880, 537), '外拉力 F（kN）', 19, anchor='rm')
    x, _ = point(8 / 12, 0)
    for y in range(195, 470, 16):
        p.line([(x, y), (x, y + 8)], LINE, 2)
    for force, color, text in [(15.6, RUST, '15.6 kN'), (7.6, TEAL, '7.6 kN')]:
        _, y = point(8 / 12, force)
        p.draw.ellipse((x - 6, y - 6, x + 6, y + 6), fill=color)
        p.text((x + 12, y - 17), text, 18, fill=color, anchor='lm', bold=True)
    p.node(920, 168, 267, 85, '螺栓轴力', 'F0 + 0.20F', fill=SAND)
    p.node(920, 274, 267, 85, '剩余夹紧力', 'F0 − 0.80F')
    p.text((1053, 411), '此图取 F0 = 14 kN', 21, fill=MUTED)
    p.text((1045, 448), '接合面仍受压', 19, fill=MUTED)


def can_fd_frame(p):
    phases = [
        ('仲裁与帧头', '标称位速率'),
        ('BRS', '启用速率切换'),
        ('数据与 CRC', '数据位速率'),
        ('ACK 与帧尾', '返回标称位速率'),
    ]
    for index, (name, detail) in enumerate(phases):
        x = 54 + 300 * index
        p.node(x, 157, 268, 102, name, detail, fill=SAND if index in (1, 2) else SAGE)
        if index > 0:
            p.arrow((x - 29, 208), (x - 3, 208))

    p.text((57, 321), 'DLC 代码与数据字节数', 25, anchor='lm', bold=True)
    lengths = (('0–8', '0–8'), ('9', '12'), ('10', '16'), ('11', '20'),
               ('12', '24'), ('13', '32'), ('14', '48'), ('15', '64'))
    for index, (dlc, length) in enumerate(lengths):
        x = 55 + 148 * index
        p.node(x, 363, 134, 101, dlc, f'{length} 字节', fill=SAND if dlc == '10' else PANEL)
    p.text((57, 517), '例：DLC = 10 的 FD 帧在数据字段传输 16 字节。', 23, anchor='lm')


def servo_duty(p):
    point = p.axis((135, 174, 1158, 455), -4.5, 5.5, '', '电机轴扭矩（N·m）', [-4, -2, 0, 2, 4])
    stages = [(0, .4, 4, '加速'), (.4, 1.6, 1.2, '巡航'),
              (1.6, 2, -3.5, '制动'), (2, 4, .8, '保持')]
    p.line([point(t / 4, torque) for start, end, torque, _ in stages for t in (start, end)], RUST, 5)
    for start, end, torque, name in stages:
        x, y = point((start + end) / 8, torque)
        p.text((x, y - 26), name, 23, fill=RUST, bold=True)
    for t in (0, .4, 1.6, 2, 4):
        x, _ = point(t / 4, 0)
        p.text((x, 482), f'{t:g}', 18)
    p.text((1158, 519), '时间（s）', 19, anchor='rm')
    p.text((65, 535), '周期 4.0 s   |   RMS 1.89 N·m   |   绝对峰值 4.00 N·m', 24, anchor='lm')


def draw_plate(index, plate):
    if index == 2:
        feedback(plate, [('电流指令', 'id*、iq*'), ('电流 PI', '输出 vd、vq'),
                         ('PWM 逆变器', '逆 Park / SVPWM'), ('PMSM', '转矩与转速')],
                 '采样 ia / ib / ic  ·  Clarke → Park(θe)', '电角度决定 dq 投影；先核对相序、角度与采样零点。',
                 feedback_node=1)
    elif index == 7:
        sequence(plate, [('发布端', '类型 / QoS 提供'), ('DDS 发现', '域与网络一致'),
                         ('端点匹配', 'QoS 请求可满足'), ('Executor', '订阅回调执行')],
                 '发现、数据传输、回调调度是三层不同的问题',
                 '有话题名但无数据 → 先查端点类型和 QoS，再查队列与回调阻塞。')
    elif index == 11:
        feedback(plate, [('空气估计', 'MAF / MAP'), ('燃油前馈', '目标 λ / 燃料'),
                         ('喷油器', '脉宽 / 压差'), ('发动机', '燃烧与排气')],
                 '氧传感器 → λ 误差 → 燃油修正', '闭环反馈有时延，目标与前馈模型需要独立校验。',
                 feedback_node=1)
    elif index == 12:
        sequence(plate, [('仿真训练', '物理参数 / 扰动'), ('接口映射', '顺序 / 单位 / 坐标'),
                         ('真机限幅', '延迟 / 速率 / 力矩'), ('分级验证', '日志 / 安全停机')],
                 '以同一组观测回放对照仿真策略和部署接口',
                 '真机误差 → 复核观测、动作和时序 → 修正模型或训练分布。')
    else:
        {
            1: trajectory, 3: bearing, 4: suspension, 5: can_bus, 6: control,
            8: beam, 9: tolerance, 10: otto, 13: mdp, 14: algorithms,
            15: dma, 16: rtos, 17: pwm, 18: tf2_timeline, 19: bolt_preload,
            20: can_fd_frame, 21: servo_duty,
        }[index](plate)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--font', type=Path, default=Path('C:/Windows/Fonts/msyh.ttc'))
    parser.add_argument('--bold', type=Path, default=Path('C:/Windows/Fonts/msyhbd.ttc'))
    parser.add_argument('--guide', metavar='ID', type=int, nargs='+', help='Render only these guide IDs')
    args = parser.parse_args()
    pack = json.loads((ASSETS / 'knowhow.json').read_text(encoding='utf-8'))
    guides = {int(guide['key'].split(':')[1]): guide for guide in pack['guides']}
    selected = args.guide or list(guides)
    for index in selected:
        if index not in guides:
            parser.error(f'Unknown guide ID: {index}')
        guide = guides[index]
        figure = guide['figure']
        plate = Plate(index, figure['title'], args.font, args.bold)
        draw_plate(index, plate)
        plate.image.save(ASSETS / 'images' / figure['asset'], 'WEBP', quality=92, method=6)
    print(f'Rendered {len(selected)} knowledge figures')


if __name__ == '__main__':
    main()
