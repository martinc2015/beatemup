"""Play a Windows release candidate with real input and save desktop evidence."""

import argparse
import ctypes
from ctypes import wintypes
import hashlib
import json
from pathlib import Path
import struct
import subprocess
import time

import numpy as np
import pyautogui
from PIL import ImageGrab


user32 = ctypes.windll.user32
user32.SetProcessDPIAware()
user32.GetForegroundWindow.restype = wintypes.HWND
user32.GetWindowThreadProcessId.argtypes = (wintypes.HWND, ctypes.POINTER(wintypes.DWORD))
user32.GetWindowTextW.argtypes = (wintypes.HWND, wintypes.LPWSTR, ctypes.c_int)
user32.SetForegroundWindow.argtypes = (wintypes.HWND,)
user32.GetClientRect.argtypes = (wintypes.HWND, ctypes.POINTER(wintypes.RECT))
user32.ClientToScreen.argtypes = (wintypes.HWND, ctypes.POINTER(wintypes.POINT))
user32.IsWindowVisible.argtypes = (wintypes.HWND,)
user32.PostMessageW.argtypes = (wintypes.HWND, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM)
user32.SetWindowPos.argtypes = (
    wintypes.HWND, wintypes.HWND, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_int, wintypes.UINT
)
user32.MonitorFromWindow.argtypes = (wintypes.HWND, wintypes.DWORD)
user32.MonitorFromWindow.restype = wintypes.HANDLE
WindowCallback = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
VIRTUAL_KEYS = {'enter': 0x0D, 'esc': 0x1B, 'space': 0x20, 'right': 0x27, 'f11': 0x7A}


class MonitorInfo(ctypes.Structure):
    _fields_ = [('size', wintypes.DWORD), ('bounds', wintypes.RECT),
                ('work_area', wintypes.RECT), ('flags', wintypes.DWORD)]


user32.GetMonitorInfoW.argtypes = (wintypes.HANDLE, ctypes.POINTER(MonitorInfo))


def monitor_bounds(window):
    info = MonitorInfo()
    info.size = ctypes.sizeof(info)
    if not user32.GetMonitorInfoW(user32.MonitorFromWindow(window, 2), ctypes.byref(info)):
        raise RuntimeError('No se pudo consultar el monitor del juego')
    bounds = info.bounds
    return bounds.left, bounds.top, bounds.right - bounds.left, bounds.bottom - bounds.top


def window_for(process_id):
    windows = []

    @WindowCallback
    def visit(window, _):
        owner = wintypes.DWORD()
        user32.GetWindowThreadProcessId(window, ctypes.byref(owner))
        if owner.value == process_id and user32.IsWindowVisible(window):
            title = ctypes.create_unicode_buffer(128)
            user32.GetWindowTextW(window, title, len(title))
            if title.value == 'Sombra del Eclipse' and client(window)[2] >= 640:
                windows.append(window)
        return True

    user32.EnumWindows(visit, 0)
    return next(iter(windows), None)


def client(window):
    bounds = wintypes.RECT()
    origin = wintypes.POINT()
    user32.GetClientRect(window, ctypes.byref(bounds))
    user32.ClientToScreen(window, ctypes.byref(origin))
    return origin.x, origin.y, bounds.right, bounds.bottom


def fills_monitor(window, bounds):
    x, y, width, height = client(window)
    left, top, screen_width, screen_height = bounds
    return x == left and y == top and 0 <= width - screen_width <= 2 and 0 <= height - screen_height <= 2


def run(executable: Path, output: Path, position: str | None = None) -> None:
    output.mkdir(parents=True, exist_ok=True)
    data = executable.read_bytes()
    header = struct.unpack_from('<I', data, 0x3c)[0]
    assert data[header:header+4] == b'PE\0\0'
    assert struct.unpack_from('<H', data, header+4)[0] == 0x8664
    flags = ['--', '--mute', '--no-save']
    record = {'sha256': hashlib.sha256(data).hexdigest(), 'bytes': len(data),
              'architecture': 'x86_64', 'arguments': flags, 'captures': {}}
    command = [str(executable), '--log-file', str(output/'godot.log')]
    if position:
        command += ['--position', position]
    startup = None
    if position:
        startup = subprocess.STARTUPINFO()
        startup.dwFlags = subprocess.STARTF_USESHOWWINDOW
        startup.wShowWindow = 4  # SW_SHOWNOACTIVATE
    process = subprocess.Popen([*command, *flags], cwd=executable.parent, startupinfo=startup)

    def snapshot(name, bounds=None):
        x, y, width, height = bounds or client(window)
        picture = ImageGrab.grab(bbox=(x, y, x + width, y + height), all_screens=True)
        picture.save(output/f'{name}.png')
        record['captures'][name] = list(picture.size)
        return np.asarray(picture.resize((160, 90)), dtype=np.float32)

    def click_at(x, y):
        left, top, width, height = client(window)
        x, y = round(x * width / 640), round(y * height / 360)
        if position:
            coords = x | (y << 16)
            user32.PostMessageW(window, 0x0200, 0, coords)
            user32.PostMessageW(window, 0x0201, 1, coords)
            user32.PostMessageW(window, 0x0202, 0, coords)
        else:
            pyautogui.click(left + x, top + y)

    def key_event(key, down):
        if position:
            virtual_key = ord(key.upper()) if len(key) == 1 else VIRTUAL_KEYS[key]
            scan = user32.MapVirtualKeyW(virtual_key, 0)
            flags = (1 << 24) if key == 'right' else 0
            if not down:
                flags |= 3 << 30
            user32.PostMessageW(window, 0x0100 if down else 0x0101, virtual_key, 1 | (scan << 16) | flags)
        elif down:
            pyautogui.keyDown(key)
        else:
            pyautogui.keyUp(key)

    def press(key):
        key_event(key, True)
        time.sleep(0.04)
        key_event(key, False)

    try:
        deadline = time.monotonic() + 20.0
        while not (window := window_for(process.pid)):
            if process.poll() is not None or time.monotonic() > deadline:
                raise RuntimeError('No apareció la ventana del ejecutable')
            time.sleep(0.1)
        if position:
            # Keep captures on the game window without taking keyboard focus.
            topmost = wintypes.HWND(-1)
            no_move_or_resize_or_activate = 0x0013
            if not user32.SetWindowPos(window, topmost, 0, 0, 0, 0, no_move_or_resize_or_activate):
                raise RuntimeError('No se pudo dejar visible la ventana de prueba')
        deadline = time.monotonic() + 5.0
        while not position and user32.GetForegroundWindow() != window:
            user32.SetForegroundWindow(window)
            x, y, width, height = client(window)
            pyautogui.click(x + width * 3 // 4, y + height // 2)
            if time.monotonic() > deadline:
                raise RuntimeError('La ventana de la prueba no recibió el foco')
        time.sleep(0.65)
        bounds = monitor_bounds(window)
        if fills_monitor(window, bounds):
            raise RuntimeError(f'El juego no arrancó en ventana: {client(window)}')
        title = snapshot('01_portada')
        click_at(231,206)
        time.sleep(0.3)
        options = snapshot('01a_opciones')
        press('esc')
        time.sleep(0.2)
        click_at(103,206)
        time.sleep(0.3)
        sectors = snapshot('01b_sectores')
        press('esc')
        time.sleep(0.2)
        press('enter')
        time.sleep(1.4)
        key_event('right', True)
        try:
            for key in ('x', 'z', 'z', 'v', 'z', 'enter'):
                press(key)
                time.sleep(0.16)
        finally:
            key_event('right', False)
        active = snapshot('02_combate')
        press('space')
        time.sleep(0.35)
        paused = snapshot('03_pausa')
        click_at(450,229)
        time.sleep(0.3)
        paused_options = snapshot('03a_opciones_en_pausa')
        press('3')
        time.sleep(0.2)
        snapshot('03b_calidad_modificada')
        press('esc')
        time.sleep(0.25)
        pause_return = snapshot('03c_vuelta_a_pausa')
        press('space')
        press('f11')
        time.sleep(0.45)
        fullscreen_rect = client(window)
        record['fullscreen_matches_desktop'] = fills_monitor(window, bounds)
        snapshot('04_pantalla_completa', bounds if record['fullscreen_matches_desktop'] else fullscreen_rect)
        record['fullscreen_client_rect'] = list(fullscreen_rect)
        record['title_diff'] = float(np.abs(title - active).mean())
        record['pause_diff'] = float(np.abs(active - paused).mean())
        record['options_diff'] = float(np.abs(title - options).mean())
        record['sectors_diff'] = float(np.abs(title - sectors).mean())
        record['paused_options_diff'] = float(np.abs(paused - paused_options).mean())
        record['pause_return_diff'] = float(np.abs(paused - pause_return).mean())
        if position:
            user32.PostMessageW(window, 0x0010, 0, 0)  # WM_CLOSE
        else:
            pyautogui.hotkey('alt', 'f4')
        record['exit_code'] = process.wait(timeout=8)
        if not record['fullscreen_matches_desktop'] or record['exit_code'] != 0 or min(record['title_diff'],record['pause_diff'],record['options_diff'],record['sectors_diff']) < 7:
            raise RuntimeError(f'Cambios de estado incompletos: {record}')
        if record['paused_options_diff'] < 7 or record['pause_return_diff'] > 8:
            raise RuntimeError(f'Retorno de opciones a pausa incompleto: {record}')
    finally:
        if process.poll() is None:
            process.terminate()
            process.wait(timeout=5)
        (output/'smoke.json').write_text(json.dumps(record, indent=2), encoding='utf-8')


if __name__ == '__main__':
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument('executable', type=Path)
    args.add_argument('output', type=Path)
    args.add_argument('--position', help='Posición x,y en el escritorio virtual. Envía las entradas a la ventana del juego.')
    parsed = args.parse_args()
    run(parsed.executable.resolve(), parsed.output.resolve(), parsed.position)
