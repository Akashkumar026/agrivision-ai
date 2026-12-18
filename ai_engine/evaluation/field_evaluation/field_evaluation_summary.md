# Separate Field Evaluation Summary (DigiGreen India)

- **Total Field Images**: `110`
- **Supported Classes (exact match in 24-class model)**: `49` images across `8` classes
- **Unsupported / Out-of-Distribution Classes**: `61` images across `3` classes
- **Supported Accuracy**: `0.0000`

## Supported Field Classes
| Class | Support | Correct | Accuracy | Mean Conf |
| :--- | :---: | :---: | :---: | :---: |
| `chilli/healthy` | 6 | 0 | 0.0000 | 0.6603 |
| `groundnut/healthy` | 5 | 0 | 0.0000 | 0.7552 |
| `radish/healthy` | 2 | 0 | 0.0000 | 0.5366 |
| `rice/healthy` | 16 | 0 | 0.0000 | 0.5747 |
| `rice/leaf_blast` | 5 | 0 | 0.0000 | 0.6004 |
| `tomato/early_blight` | 2 | 0 | 0.0000 | 0.9340 |
| `tomato/healthy` | 11 | 0 | 0.0000 | 0.6523 |
| `tomato/late_blight` | 2 | 0 | 0.0000 | 0.7737 |

## Unsupported / Out-of-Distribution Field Classes
| Field Label | Support | Mean Conf | Top Predicted Classes |
| :--- | :---: | :---: | :--- |
| `chilli/anthracnose` | 8 | 0.6878 | `{'groundnut/early_leaf_spot': 3, 'groundnut/late_leaf_spot': 2, 'groundnut/rust': 1}` |
| `chilli/leaf_curl_virus` | 44 | 0.6764 | `{'groundnut/rust': 13, 'groundnut/early_leaf_spot': 10, 'groundnut/late_leaf_spot': 9}` |
| `groundnut/leaf_spot` | 9 | 0.7715 | `{'groundnut/healthy': 3, 'groundnut/late_leaf_spot': 3, 'groundnut/rust': 2}` |
