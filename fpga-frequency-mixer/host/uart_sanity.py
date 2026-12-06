import serial

PORT = "/dev/ttyUSB1"
BAUD = 115200
TIMEOUT = 5

print(f"Opening {PORT} at {BAUD} baud...")

with serial.Serial(PORT, BAUD, timeout=TIMEOUT) as ser:
    ser.reset_input_buffer()
    ser.reset_output_buffer()

    print("Sending compute command: 0xC0")
    ser.write(bytes([0xC0]))
    ser.flush()

    print("Waiting for completion byte 0xE0...")
    response = ser.read(1)

    if not response:
        print("FAIL: No response received.")
    elif response == b"\xE0":
        print("PASS: Received completion byte 0xE0.")
        print("UART RX, UART TX, control FSM, and accelerator completion path are working.")
    else:
        print(f"FAIL: Unexpected byte received: 0x{response.hex()}")