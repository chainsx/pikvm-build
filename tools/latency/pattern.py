#!/usr/bin/env python3
"""Fullscreen test source. Needs PyGObject, GTK 4 and Cairo on the HDMI host."""
import argparse
import time

import gi

gi.require_version('Gtk', '4.0')
from gi.repository import GLib, Gtk


def motion(_controller, x, _y):
    global right
    right = x >= area.get_width() / 2


def draw(_area, ctx, width, height):
    stamp = (int(time.time() * 1000) & 0xffff) | 0x5a0000
    ctx.set_source_rgb(.1, .1, .1)
    ctx.paint()
    # Two complementary cells echo which half contains the USB pointer.
    ctx.set_source_rgb(1, 1, 1)
    ctx.rectangle(width * (1 + right) / 32, height * .4, width / 32, height * .2)
    ctx.fill()
    for bit in range(24):
        if stamp & (1 << bit):
            ctx.set_source_rgb(1, 1, 1)
            ctx.rectangle(width * (bit + 4) / 32, height * .4, width / 32, height * .2)
            ctx.fill()
    for i in range(120):
        ctx.set_source_rgb(((i + stamp / 100) % 20) / 20, .45, .6)
        ctx.rectangle(i * width / 120, 0, width / 120, height / 4)
        ctx.fill()
    # Reference patches and a high-contrast luma grating for checking detail.
    for i, rgb in enumerate([(0, 0, 0), (1, 1, 1), (1, 0, 0), (0, 1, 0), (0, 0, 1), (.5, .5, .5)]):
        ctx.set_source_rgb(*rgb)
        ctx.rectangle(i * width / 8, height * .85, width / 8, height * .15)
        ctx.fill()
    for x in range(width * 3 // 4, width, 4):
        ctx.set_source_rgb(1, 1, 1)
        ctx.rectangle(x, height * .85, 2, height * .15)
        ctx.fill()
    ctx.set_font_size(32)
    ctx.move_to(width / 4, height * .78)
    ctx.show_text(f'PiKVM    {width} x {height}    {stamp & 0xffff:05d}')


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('seconds', type=int, nargs='?', default=60)
args = parser.parse_args()
if not 1 <= args.seconds <= 3600:
    parser.error('duration must be 1..3600 seconds')
Gtk.init()
loop = GLib.MainLoop()
window = Gtk.Window(title='PiKVM video test')
area = Gtk.DrawingArea()
right = False
pointer = Gtk.EventControllerMotion.new()
pointer.connect('enter', motion)
pointer.connect('motion', motion)
area.add_controller(pointer)
area.set_draw_func(draw)
area.add_tick_callback(lambda *_: area.queue_draw() or True)
window.set_child(area)
window.connect('close-request', lambda *_: loop.quit())
window.fullscreen()
window.present()
GLib.timeout_add_seconds(args.seconds, loop.quit)
loop.run()
window.destroy()
