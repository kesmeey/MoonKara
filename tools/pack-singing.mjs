// Offline build only. This is a converter for one pinned Wav2Vec2 checkpoint,
// not a general safetensors reader. No executable model code is downloaded.
import { readFileSync, writeFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { endianness } from "node:os";

const [, , source, destination] = process.argv;
if (!destination || endianness() !== "LE") throw Error("Expected checkpoint and output path on a little-endian machine");
const file = readFileSync(source);
if (createHash("sha256").update(file).digest("hex") !== "4d1d6fbb543534ab32bcceac5f5a42052c7fde3d16a83cbbce858473d5735042") {
  throw Error("Unexpected NextFire checkpoint");
}
const base = 8 + Number(file.readBigUInt64LE());
const header = JSON.parse(file.subarray(8, base));
function weights(name) {
  const { dtype, data_offsets: [start, end] } = header[name];
  if (dtype !== "F32") throw Error("Unexpected type for " + name);
  return new Float32Array(file.buffer, file.byteOffset + base + start, (end - start) / 4);
}

// Small subset of the ONNX protobuf wire format. Negative shape constants
// use int64 raw_data. All varints here are nonnegative and fit in 32 bits.
const cat = parts => Buffer.concat(parts);
function uint(n) {
  const bytes = [];
  while (n >= 128) {
    bytes.push((n & 127) | 128);
    n >>>= 7;
  }
  return Buffer.from([...bytes, n]);
}
const num = (id, value) => cat([uint(8 * id), uint(value)]);
function bytes(id, value) {
  const data = typeof value === "string" ? Buffer.from(value) : value;
  return cat([uint(8 * id + 2), uint(data.length), data]);
}
function info(name, dims) {
  const shape = cat(dims.map(d => bytes(1, typeof d === "string" ? bytes(2, d) : num(1, d))));
  return cat([bytes(1, name), bytes(2, bytes(1, cat([num(1, 1), bytes(2, shape)])))]);
}
function attribute([key, value]) {
  const fields = Array.isArray(value)
    ? [num(20, 7), ...value.map(i => num(8, i))]
    : [num(20, 2), num(3, value)];
  return bytes(5, cat([bytes(1, key), ...fields]));
}
const graph = [bytes(2, "MoonKara-Japanese-Karaoke"), bytes(11, info("samples", [1, "length"])),
  bytes(12, info("logits", [1, "frames", 32]))];
let serial = 0;
function tensor(name, shape, data, type = 1) {
  const raw = Buffer.from(data.buffer, data.byteOffset, data.byteLength);
  graph.push(bytes(5, cat([...shape.map(d => num(1, d)), num(2, type), bytes(8, name), bytes(9, raw)])));
  return name;
}
const parameter = name => tensor(name, header[name].shape, weights(name));
function node(op, inputs, attrs = {}, outputs = ["v" + serial++]) {
  graph.push(bytes(1, cat([...inputs.map(n => bytes(1, n)), ...outputs.map(n => bytes(2, n)),
    bytes(4, op), ...Object.entries(attrs).map(attribute)])));
  return outputs[0];
}
function reshape(x, shape) {
  const dims = tensor("shape" + serial++, [shape.length], BigInt64Array.from(shape, BigInt), 7);
  return node("Reshape", [x, dims]);
}
const transpose = (x, perm = [0, 2, 1]) => node("Transpose", [x], { perm });
const add = (x, y) => node("Add", [x, y]);
const mul = (x, y) => node("Mul", [x, y]);
const matmul = (x, y) => node("MatMul", [x, y]);
const norm = (x, name) => node("LayerNormalization",
  [x, parameter(name + ".weight"), parameter(name + ".bias")], { axis: 2 });
const scalar = value => tensor("s" + serial++, [], new Float32Array([value]));
const half = scalar(0.5), one = scalar(1), sqrt2 = scalar(Math.SQRT2), attentionScale = scalar(0.125);
const zero = tensor("zero", [], new Int8Array(1), 3);
const gelu = x => mul(mul(x, half), add(one, node("Erf", [node("Div", [x, sqrt2])])));

// Per-output-channel int8 weights, dynamic uint8 activations. Keep the
// convolutional frontend, attention products and normalizations in float32.
function linear(x, name) {
  const key = name + ".weight";
  const [rows, cols] = header[key].shape;
  const w = weights(key), scales = new Float32Array(rows), q = new Int8Array(rows * cols);
  for (let row = 0; row < rows; row++) {
    const offset = row * cols;
    let peak = 0;
    for (let k = 0; k < cols; k++) peak = Math.max(peak, Math.abs(w[offset + k]));
    scales[row] = peak / 127 || 1;
    for (let k = 0; k < cols; k++) q[k * rows + row] = Math.round(w[offset + k] / scales[row]);
  }
  const qx = name + ".x", sx = name + ".scale", zx = name + ".zero";
  node("DynamicQuantizeLinear", [x], {}, [qx, sx, zx]);
  const dot = node("MatMulInteger", [qx, tensor(key, [cols, rows], q, 3), zx, zero]);
  const scale = mul(sx, tensor(key + ".scale", [rows], scales));
  return add(mul(node("Cast", [dot], { to: 1 }), scale), parameter(name + ".bias"));
}

let x = reshape("samples", [1, 1, -1]);
for (let i = 0; i < 7; i++) {
  const name = "wav2vec2.feature_extractor.conv_layers." + i;
  x = node("Conv", [x, parameter(name + ".conv.weight"), parameter(name + ".conv.bias")],
    { strides: [i === 0 ? 5 : 2] });
  x = gelu(norm(transpose(x), name + ".layer_norm"));
  if (i !== 6) x = transpose(x);
}
x = linear(norm(x, "wav2vec2.feature_projection.layer_norm"), "wav2vec2.feature_projection.projection");

// Fold weight_norm(dim=2) into the grouped positional convolution. Asymmetric
// padding is the original 64 samples on each side with its final output removed.
const pos = "wav2vec2.encoder.pos_conv_embed.conv";
const g = weights(pos + ".weight_g"), v = weights(pos + ".weight_v");
const sums = new Float64Array(128);
for (let i = 0; i < v.length; i++) sums[i % 128] += v[i] * v[i];
for (let i = 0; i < v.length; i++) v[i] = v[i] * g[i % 128] / Math.sqrt(sums[i % 128]);
const kernel = tensor(pos + ".weight", [1024, 64, 128], v);
const positions = node("Conv", [transpose(x), kernel, parameter(pos + ".bias")], { group: 16, pads: [64, 63] });
x = add(x, transpose(gelu(positions)));

for (let i = 0; i < 24; i++) {
  const name = "wav2vec2.encoder.layers." + i + ".";
  const z = norm(x, name + "layer_norm");
  const heads = which => transpose(reshape(linear(z, name + "attention." + which + "_proj"),
    [1, -1, 16, 64]), which === "k" ? [0, 2, 3, 1] : [0, 2, 1, 3]);
  const scores = matmul(mul(heads("q"), attentionScale), heads("k"));
  const attention = matmul(node("Softmax", [scores], { axis: 3 }), heads("v"));
  const context = reshape(transpose(attention, [0, 2, 1, 3]), [1, -1, 1024]);
  x = add(x, linear(context, name + "attention.out_proj"));
  const hidden = linear(norm(x, name + "final_layer_norm"), name + "feed_forward.intermediate_dense");
  x = add(x, linear(gelu(hidden), name + "feed_forward.output_dense"));
}
node("Identity", [linear(norm(x, "wav2vec2.encoder.layer_norm"), "lm_head")], {}, ["logits"]);
const credit = "NextFire/mms-300m-ForcedAligner-karaoke-ja-Latn @ 2ab2b5f46539ee284703c281f286b01d2410ee12. " +
  "ONNX conversion and int8 quantization by MoonKara. CC BY-NC-SA 4.0 https://creativecommons.org/licenses/by-nc-sa/4.0/";
writeFileSync(destination, cat([num(1, 8), bytes(2, "MoonKara"), bytes(6, credit), bytes(8, num(2, 17)), bytes(7, cat(graph))]));
