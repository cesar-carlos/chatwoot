class Custom::DataImports::Data7::RowRecovery
  # Only the identified sales-export layout permits recovery. Generic CSV stays strict.
  EXPORT_HEADERS = (%w[
    CodEmpresa CodFilial CodProdutoVendido CodTipoOperacaoSaida DescricaoTipoOperacaoSaida
    DataVenda DiasVenda CodCondicaoPagamento DescricaoCondicaoPagamento GeraFinanceiro
    CodVendedor NomeVendedor CodCliente NomeCliente ClienteAtivo
    TipoPessoa TipoCliente CodGrupoCliente Celular EMail
    CodMunicipio NomeMunicipio CodRegiaoCliente UfMunicipio Pais
    CodLocalArmazenagem CodProduto NomeProduto CodUnidadeMedida CodGrupoProduto
    NomeGrupoProduto CodMarca NomeMarca CodigoFabricante CodigoReferencia
    CodigoOriginal CodigoFornecedor Quantidade ValorUnitarioLiquido ValorTotalLiquido
  ] + ['']).freeze
  NUMERIC_PREFIX = [0, 1, 2, 3, 6, 7, 10, 12].freeze
  STATES = %w[AC AL AP AM BA CE DF ES GO MA MT MS MG PA PB PR PE PI RJ RN RS RO RR SC SP SE TO].freeze

  def initialize(headers)
    @supported = headers == EXPORT_HEADERS
  end

  def recover(values, csv)
    return [values, []] unless @supported

    if values.size == 21 && values.last.to_s.strip.empty? && email?(values[19])
      continuation = csv.shift
      result = recover_continuation(values, continuation)
      csv.unshift(continuation) if result.last.empty? && continuation && csv.respond_to?(:unshift)
      return result
    end

    recover_extra_fields(values)
  end

  private

  def recover_extra_fields(values)
    extra = values.size - EXPORT_HEADERS.size
    if extra.in?([1, 2]) && values[19, extra + 1].all? { |value| email?(value) }
      repaired = values.first(19) + [values[19]] + values.drop(20 + extra)
      return [repaired, ['email_columns_recovered']] if aligned?(repaired)
    end
    # A malformed product suffix cannot change fields preceding it. Never shift contact positions.
    return [values.first(25) + Array.new(16), ['ignored_suffix_columns']] if extra == 1 && aligned?(values)

    [values, []]
  end

  def recover_continuation(values, continuation)
    return [values, []] unless continuation&.size == 22 && email?(continuation.first)

    return [values, []] if continuation.any? { |value| value.to_s.bytesize > DataImports::Csv::UploadValidator::MAX_FIELD_SIZE }

    repaired = values.first(19) + [values[19]] + continuation.drop(1)
    return [repaired, ['email_line_break_recovered']] if aligned?(repaired)

    [values, []]
  end

  def email?(value)
    value.to_s.strip.match?(/\A[^\s@;,"]+@[^\s@;,"]+\.[^\s@;,"]+\z/)
  end

  def aligned?(values)
    prefix_aligned?(values) && location_aligned?(values)
  end

  def prefix_aligned?(values)
    NUMERIC_PREFIX.all? { |index| values[index].to_s.match?(/\A\d+\z/) } &&
      values[14] == 'S' && values[15] == 'F' && values[16] == 'C'
  end

  def location_aligned?(values)
    values[20].to_s.match?(/\A\d+\z/) && values[21].present? &&
      STATES.include?(values[23]) && values[24] == 'BR'
  end
end
