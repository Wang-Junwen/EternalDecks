# 规则校验结果模型 (支持结构化错误码与中文规则提示)
class_name ValidationResult
extends RefCounted

var is_valid: bool = false
var error_code: StringName = &""
var error_message: String = ""
var hint_message: String = ""

static func success() -> ValidationResult:
	var res = ValidationResult.new()
	res.is_valid = true
	return res

static func failure(code: StringName, msg: String, hint: String = "") -> ValidationResult:
	var res = ValidationResult.new()
	res.is_valid = false
	res.error_code = code
	res.error_message = msg
	res.hint_message = hint
	return res
