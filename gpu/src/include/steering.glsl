// The chance of steering up a slope (`steering_chance_d`), for dish `d` (its receptor-noise scale is its own): from the motion table
// (`include/lookup.glsl` before this, and the buffers P and TABLE). `window` is the steering window in seconds, which is a constant of SimConstants
// and no slot of P: the caller passes it. erf by the Chebyshev fit of Numerical Recipes' erfc (fractional error under 1.2e-7).

float erfc_fit(float x) {
	float z = abs(x), t = 1.0 / (1.0 + 0.5 * z);
	float r = t * exp(-z * z - 1.26551223 + t * (1.00002368 + t * (0.37409196 + t * (0.09678418 + t * (-0.18628806 + t * (0.27886807 + t * (-1.13520398 + t * (1.48851587 + t * (-0.82215223 + t * 0.17087277)))))))));
	return x >= 0.0 ? r : 2.0 - r;
}
float steering_chance_d(uint d, float speed, float sense_range, float c, float gradient, float window) {
	float s = speed * gradient / (P[P_DETECTION_FLOOR] + c);
	float eps = min(P[P_GRADIENT_NOISE] * (P[P_REFERENCE_SENSE] / sense_range) * sqrt(DPF(d, DP_NOISE_REFERENCE) / max(c, 1e-5)), 5.0);
	float f, along, across;
	lookup(s, eps, f, along, across);
	float z = f * sqrt(window / (2.0 * max(along, 1e-6)));
	return 0.5 * erfc_fit(-z * 0.70710678);
}
