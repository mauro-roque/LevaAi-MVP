import { AppError, ensure } from "./validation.mjs";
/** Centraliza a criação de preferências de pagamento e o modo demonstrativo. */
export function createPayments(config) {
  /** Chama o Mercado Pago e padroniza falhas transitórias do gateway. */
  async function gateway(path, options = {}) {
    ensure(
      config.mpToken,
      "Pix real ainda não configurado. Configure o gateway no servidor.",
      503,
    );
    let response;
    try {
      response = await fetch(`https://api.mercadopago.com/v1/payments${path}`, {
        ...options,
        headers: {
          Authorization: `Bearer ${config.mpToken}`,
          "Content-Type": "application/json",
          ...options.headers,
        },
        signal: AbortSignal.timeout(20000),
      });
    } catch {
      throw new AppError(
        "Não foi possível consultar o Pix. Tente novamente; não será gerada cobrança duplicada.",
        503,
      );
    }
    ensure(
      response.ok,
      "O gateway não autorizou a operação Pix. Confira a configuração da conta.",
      502,
    );
    return response.json();
  }
  return {
    /** Cria a cobrança Pix após o aceite do prestador. */
    async create(booking, user) {
      if (config.demo)
        return {
          gateway: "demo",
          externalId: `demo-${booking.id}`,
          status: "pendente",
          qrCode: "",
          qrImage: "",
          demo: true,
        };
      const result = await gateway("", {
        method: "POST",
        headers: { "X-Idempotency-Key": booking.id },
        body: JSON.stringify({
          transaction_amount: booking.data.totalCents / 100,
          description: "Frete RotaCerta",
          payment_method_id: "pix",
          external_reference: booking.id,
          payer: { email: user.email },
        }),
      });
      return {
        gateway: "mercado_pago",
        externalId: String(result.id),
        status: "pendente",
        qrCode: result.point_of_interaction?.transaction_data?.qr_code || "",
        qrImage:
          result.point_of_interaction?.transaction_data?.qr_code_base64 || "",
        demo: false,
      };
    },
    /** Consulta e valida o estado de uma cobrança contra a solicitação. */
    async check(payment, booking) {
      if (payment.gateway === "demo") return payment.status;
      const result = await gateway(`/${payment.external_id}`);
      ensure(
        result.external_reference === booking.id &&
          result.currency_id === "BRL" &&
          result.payment_method_id === "pix" &&
          Math.round(result.transaction_amount * 100) === payment.amount_cents,
        "O pagamento não corresponde à solicitação.",
        409,
      );
      return result.status === "approved"
        ? "aprovado"
        : ["rejected", "cancelled", "refunded", "charged_back"].includes(
              result.status,
            )
          ? "recusado"
          : "pendente";
    },
  };
}
