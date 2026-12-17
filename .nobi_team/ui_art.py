"""工作室的矢量图标与插图。按显示尺寸生成，避免依赖图标字体。"""

from functools import lru_cache

from PySide6.QtCore import QByteArray, Qt
from PySide6.QtGui import QIcon, QPainter, QPixmap
from PySide6.QtSvg import QSvgRenderer


_LINES = {
    'members': '<circle cx="9" cy="8" r="3.5"/><path d="M2 20v-1a6 6 0 0 1 6-6h2a6 6 0 0 1 6 6v1M16 5a3.5 3.5 0 0 1 0 6M18 14a5 5 0 0 1 4 5v1"/>',
    'sessions': '<path d="M14 14H8l-5 4V6a3 3 0 0 1 3-3h10a3 3 0 0 1 3 3v4M8 8h6"/><path d="M9 17v1a2 2 0 0 0 2 2h6l4 2v-8a2 2 0 0 0-2-2h-2"/>',
    'chart': '<path d="M4 20V10M12 20V4M20 20V14" stroke-width="3"/>',
    'sun': '<circle cx="12" cy="12" r="4.2"/><path d="M12 1.5V4M12 20V22.5M1.5 12H4M20 12H22.5M4.5 4.5L6.3 6.3M17.7 17.7L19.5 19.5M4.5 19.5L6.3 17.7M17.7 6.3L19.5 4.5"/>',
    'moon': '<path d="M20.9 14.5A9.1 9.1 0 0 1 9.5 3.1A9.1 9.1 0 1 0 20.9 14.5Z"/>',
    'grid': '<rect x="3" y="3" width="7" height="7" rx="2"/><rect x="14" y="3" width="7" height="7" rx="2"/><rect x="3" y="14" width="7" height="7" rx="2"/><rect x="14" y="14" width="7" height="7" rx="2"/>',
    'book': '<path d="M12 6Q8 3 2 5v14q6-2 10 1q4-3 10-1V5q-6-2-10 1v14"/>',
    'key': '<circle cx="8" cy="15" r="5.5"/><path d="m12 11 9-9m-5 5 3 3m0-6 3 3"/>',
    'gear': '<path d="M10 2h4l.6 2.5 2.5 1.3 2.4-.7 2 3.5-1.9 1.9v3l1.9 1.9-2 3.5-2.4-.7-2.5 1.3L14 22h-4l-.6-2.5-2.5-1.3-2.4.7-2-3.5 1.9-1.9v-3L2.5 8.6l2-3.5 2.4.7 2.5-1.3Z"/><circle cx="12" cy="12" r="3.4"/>',
    'search': '<circle cx="10.5" cy="10.5" r="7.5"/><path d="m16 16 5 5"/>',
    'plus': '<path d="M12 4v16M4 12h16"/>',
    'right': '<path d="m9 5 7 7-7 7"/>',
    'down': '<path d="m5 9 7 7 7-7"/>',
    'back': '<path d="M21 12H3m8-8-8 8 8 8"/>',
    'check': '<path d="m4 12 5 5 11-11"/>',
    'clock': '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3.5 2"/>',
    'copy': '<rect x="8" y="8" rx="2" width="13" height="13"/><path d="M15 5V4a1 1 0 0 0-1-1H5a2 2 0 0 0-2 2v9q0 1 2 1"/>',
    'edit': '<path d="M3 21l1.5-6L17 2.5q1-1 2 0L21.5 5q1 1 0 2L9 19.5Z M15 5l4 4"/>',
    'reply': '<path d="M2 10 10 3v5c8 0 11 5 12 13-3-5-6-7-12-7v4Z"/>',
    'live': '<path d="M2 12h5l3-8 4 16 3-8h5"/>',
    'send': '<path d="m3 10 18-7-7 18-3-8-8-3Zm8 3L21 3"/>',
    'refresh': '<path d="M21 4v6h-6M3 20v-6h6M4 9a9 9 0 0 1 16-1M20 15a9 9 0 0 1-16 1"/>',
    'box': '<path d="M3 14V7l4-4h10l4 4v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-5h5l1 2h6l1-2h5M4 7h16"/>',
    'chip': '<rect x="5" y="5" width="14" height="14" rx="3"/><rect x="9" y="9" width="6" height="6" rx="1"/><path d="M9 2v3m6-3v3M9 19v3m6-3v3M2 9h3m-3 6h3m14-6h3m-3 6h3"/>',
    'note': '<path d="M14 3H5a1 1 0 0 0-1 1v16a1 1 0 0 0 1 1h14q1 0 1-1V9Zm0 0v6h6M8 13h8m-8 4h6"/>',
    'flag': '<path d="M5 22V4c6-5 9 4 16 0v10c-7 4-10-5-16 0"/>',
    'close': '<path d="m6 6 12 12M6 18 18 6"/>',
}


@lru_cache(maxsize=160)
def render(body, width=24, height=24, size=24):
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width} {height}">{body}</svg>'
    pix = QPixmap(size * 2, round(size * 2 * height / width))
    pix.fill(Qt.transparent)
    painter = QPainter(pix)
    QSvgRenderer(QByteArray(svg.encode())).render(painter)
    painter.end()
    pix.setDevicePixelRatio(2)
    return pix


def icon(name, color="#919191", size=20):
    body = f'<g fill="none" stroke="{color}" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">{_LINES[name]}</g>'
    return QIcon(render(body, size=size))


def _bunny(dark):
    coat, ink = ("#f2f3f4", "#151515") if dark else ("#202020", "#ffffff")
    return f"""
    <path d="M12 22C5-2 22-6 22 19L26 19C29-6 43 0 35 23C49 35 40 46 24 46C5 46 -1 34 12 22Z" fill="{coat}" stroke="{ink}" stroke-width="1.4"/>
    <path d="M15 18Q11 5 15 6Q18 6 18 18 M30 18Q32 6 35 7Q37 9 33 19" fill="{ink}" opacity=".22"/>
    <g fill="{ink}"><ellipse cx="16" cy="32" rx="2" ry="2.5"/><ellipse cx="30" cy="32" rx="2" ry="2.5"/>
    <path d="M21 35Q23 33 25 35Q23 39 21 35"/></g>
    <path d="M35 24Q32 14 24 16Q25 24 35 24" fill="#639fff"/>
    <path d="M35 24Q34 13 47 14Q46 23 35 24" fill="#2f75d8"/>
    """


def logo(size=44, dark=True):
    return render(_bunny(dark), 48, 48, size)


def welcome(size=220, dark=True):
    bg, mid, fg = ("#2b2b2b", "#474747", "#c9c9c9") if dark else ("#efefef", "#d9d9d9", "#515151")
    art = f"""
        <circle cx="116" cy="75" r="69" fill="{bg}"/>
        <path d="M25 117H201" fill="none" stroke="{mid}" stroke-width="4" stroke-linecap="round"/>
        <path d="M53 115Q53 54 96 54Q138 54 135 115Z" fill="{mid}"/>
        <path d="M66 115Q78 83 107 81Q138 87 145 115" fill="#417edc"/>
        <g transform="translate(58,4) scale(1.9)">{_bunny(dark)}</g>
        <rect x="105" y="110" width="72" height="5" rx="2.5" fill="{fg}"/>
        <path d="M124 78Q124 74 128 74H181Q185 74 184 78L177 110H117Z" fill="{mid}" stroke="{fg}" stroke-width="1.7"/>
        <path d="M150 97Q140 97 141 88Q150 88 150 97M150 97Q150 84 163 84Q163 97 150 97" fill="{fg}"/>
        <rect x="41" y="109" width="39" height="6" rx="2" fill="{fg}"/>
        <rect x="44" y="102" width="38" height="6" rx="2" fill="#6193ec"/>
        <path d="M52 35L54 41L60 43L54 45L52 51L50 45L44 43L50 41ZM179 26L182 34L190 37L182 40L179 48L176 40L168 37L176 34Z" fill="#6193ec"/>
    """
    return render(art, 224, 146, size)


# 七个不同轮廓的单色头像。小尺寸也能辨别耳朵、面罩和纹路。
_FACES = (
    '<path d="M7 26 6 7 19 15Q24 13 29 15L42 7 41 26 44 30 24 42 4 30Z"/><path d="M6 28Q17 27 21 34M42 28Q31 27 27 34"/>',
    '<path d="M13 17C5-2 21-2 21 14L27 14C27-2 43-2 35 17Q42 21 42 29Q41 41 24 41Q7 41 6 29Q6 21 13 17Z"/>',
    '<path d="M8 21C-1 10 14 2 18 13Q24 11 30 13C34 2 49 10 40 21Q48 42 24 42Q0 42 8 21Z"/><ellipse cx="24" cy="33" rx="8.5" ry="6.5"/>',
    '<path d="M7 28 8 8 19 14Q24 13 29 14L40 8 41 28Q41 41 24 41Q7 41 7 28Z"/><path d="M3 29H11M3 34L11 32M37 29H45M37 32L45 34M21 14V18M27 14V18"/>',
    '<path d="M8 27C-1 28 4 3 16 12Q24 9 32 12C44 3 49 28 40 27Q41 41 24 41Q7 41 8 27Z"/><path d="M8 27L14 17M40 27L34 17"/>',
    '<path d="M9 18Q24 5 39 18C49 33 37 42 24 42S-1 33 9 18"/><path d="M8 18C-1 9 13 0 18 12M30 12C35 0 49 9 40 18"/><circle cx="15" cy="26" r="5"/><circle cx="33" cy="26" r="5"/>',
    '<path d="M7 19 6 10 15 13Q24 7 33 13L42 10 41 19Q47 41 24 41Q1 41 7 19Z"/><path d="M5 22Q24 13 43 22M20 14L24 18 28 14"/>',
)


def avatar(index, size=34, dark=True):
    ink = "#d0d0d0" if dark else "#434343"
    bg = "#282828" if dark else "#e9e9e9"
    face = f"""
        <circle cx="24" cy="24" r="24" fill="{bg}"/>
        <g transform="translate(4.5,4.5) scale(.81)" stroke="{ink}" stroke-width="2.5" stroke-linejoin="round" stroke-linecap="round" fill="none">
            {_FACES[index % len(_FACES)]}
            <g fill="{ink}" stroke="none">
                <ellipse cx="15" cy="26" rx="2.2" ry="2.6"/><ellipse cx="33" cy="26" rx="2.2" ry="2.6"/>
                <path d="M21 30Q24 28.2 27 30Q24 35 21 30"/>
            </g>
        </g>
    """
    return render(face, 48, 48, size)
