// Package vulndemo は、検査の確認用（#59）。脆弱性が知られている古い部品を、わざと呼んでいる。マージしない。
package vulndemo

import "gopkg.in/yaml.v2"

// Parse は、古い yaml.v2 の Unmarshal を呼ぶ。
func Parse(b []byte) (map[string]any, error) {
	var v map[string]any
	err := yaml.Unmarshal(b, &v)
	return v, err
}
