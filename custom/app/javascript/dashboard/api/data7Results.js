/* global axios */
import DataImportsAPI from 'dashboard/api/dataImports';

export default {
  list(id, params, signal) {
    return axios.get(`${DataImportsAPI.url}/${id}/row_results`, {
      params,
      signal,
    });
  },
  download(id, result) {
    return axios.get(`${DataImportsAPI.url}/${id}/row_results.csv`, {
      params: { result },
      responseType: 'blob',
    });
  },
};
