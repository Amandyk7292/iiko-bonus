const forteService = require('../services/forte.service');
const forteWidgetService = require('../services/forte-widget.service');
const orderPaymentState = require('../services/order-payment-state.service');
const paymentOperations = require('../services/payment-operations.service');
const { isSafeWidgetFallbackError } = paymentOperations;
const { priceOrder } = require('../services/order.service');
const { priceCheckoutBonus, releaseCheckoutBonus } = require('../services/checkout-bonus.service');
const { deliveryBudget } = require('../services/delivery-budget.service');
const {
  priceCheckoutDelivery,
  FREE_DELIVERY_THRESHOLD,
  readDeliveryQuoteSelection,
} = require('../services/checkout-delivery-pricing.service');
const { getCitiesWithPoints } = require('../services/location.service');
const { normalizeOrderType } = require('../services/checkout.service');
const { resolveCheckout } = require('../services/delivery-branch.service');
const {
  reserveCheckoutPhoto,
  assertExistingPhoto,
} = require('../services/pickup-photo-gift.service');
const { forecastOrderEta } = require('../services/eta.service');
const { SingleFlight } = require('../utils/single-flight.util');
const {
  attachPromotionReservation,
  releasePromotionReservation,
  reservePromotionForCheckout,
} = require('../services/commerce-marketing.service');
const {
  attachOrderReservations,
  commitOrderReservations,
  releaseCheckoutRequest,
  reserveCheckout,
} = require('../services/inventory.service');
const {
  ONLINE_ORDERING_DISABLED_MESSAGE,
  getOnlineOrderingConfig,
} = require('../services/online-ordering.service');

const checkoutRequests = new SingleFlight();
const checkoutPhotoRequests = new Map();
const personalAccount = require('../services/personal-account.service');
const CHECKOUT_ID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const PAYMENT_TOKEN_PATTERN = /^[A-Za-z0-9._~-]{8,100}$/;
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const publicError = (error, fallback) => (error.statusCode ? error.message : fallback);
const existingForteRequest = async (customerId, checkoutId) => {
  const results = await Promise.allSettled([
    forteWidgetService.existingRequest(customerId, checkoutId),
    forteService.existingRequest(customerId, checkoutId),
  ]);
  return results.find((result) => result.status === 'fulfilled' && result.value)?.value || null;
};

const availability = async (req, res) => {
  try {
    const orderingConfig = await getOnlineOrderingConfig();
    if (orderingConfig.disabled) {
      return res.json({
        success: true,
        available: false,
        onlineOrderingDisabled: true,
        integration: null,
        fallbackActive: false,
        testMode: false,
        savedCard: null,
        cardSetup: false,
        googlePay: false,
        applePay: false,
        message: ONLINE_ORDERING_DISABLED_MESSAGE,
      });
    }
  } catch (error) {
    return res.status(error.statusCode || 503).json({
      success: false,
      available: false,
      onlineOrderingDisabled: true,
      error: 'Онлайн-заказы временно недоступны. Попробуйте позже.',
      code: error.code || 'ONLINE_ORDERING_CONFIG_UNAVAILABLE',
      retryable: true,
    });
  }
  const decision = await paymentOperations.getForteCheckoutDecision();
  const widgetAvailable = decision.effectiveIntegration === 'widget';
  const service = widgetAvailable ? forteWidgetService : forteService;
  const available = service.availability();
  const paymentMethods = widgetAvailable
    ? await forteWidgetService.listPaymentMethods(req.customerAuth.id).catch(() => [])
    : [];
  res.json({
    success: true,
    available,
    integration: widgetAvailable ? 'widget' : available ? 'hosted_page' : null,
    fallbackActive: decision.fallbackActive,
    testMode: available && service.config().test,
    savedCard: paymentMethods.find((method) => method.isDefault) || null,
    cardSetup: widgetAvailable,
    googlePay: widgetAvailable,
    applePay: widgetAvailable && forteWidgetService.config().applePayEnabled === true,
    ...(!available && {
      message: 'Оплата картой ForteBank временно недоступна.',
    }),
  });
};

const quotePayment = async (req, res) => {
  try {
    normalizeOrderType(req.body?.orderType ?? req.body?.fulfillmentType ?? 'pickup');
    const cities = await getCitiesWithPoints({
      throwOnError: true,
      applyDeliveryAvailability: false,
    });
    const checkout = await resolveCheckout(req.body, cities);
    let pricing = await priceOrder(req.body?.items, req.body?.promoCode, {
      deliveryFee: checkout.deliveryFee,
      branchId: checkout.branchId,
      customerId: req.customerAuth.id,
      orderType: checkout.orderType,
      scheduledAt: checkout.scheduledAt,
      fulfillmentType: checkout.effectiveFulfillmentType,
    });
    const deliveryQuote = await priceCheckoutDelivery(
      { checkout, pricing, customerId: req.customerAuth.id, customerPhone: req.customerAuth.phone },
      {
        phase: 'quote',
        version: req.body?.deliveryQuoteVersion,
      },
    );
    pricing = await priceCheckoutBonus({
      pricing: deliveryQuote.pricing,
      customerId: req.customerAuth.id,
      useBonuses: req.body?.useBonuses === true,
    });
    const eta = await forecastOrderEta({
      branchId: checkout.branchId,
      orderType: checkout.effectiveFulfillmentType,
      scheduledAt: checkout.scheduledAt,
      preparationMinutes: pricing.preparationMinutes,
      deliveryAddress: checkout.deliveryAddress,
      deliveryDistanceKm: checkout.deliveryDistanceKm,
    });
    return res.json({
      success: true,
      subtotal: pricing.subtotal,
      discount: pricing.discount,
      deliveryFee: pricing.deliveryFee,
      total: pricing.total,
      bonusAvailable: pricing.bonusAvailable,
      bonusMaximum: pricing.bonusMaximum,
      bonusSpent: pricing.bonusSpent,
      promoCode: pricing.promoCode,
      branchId: checkout.branchId,
      deliveryDistanceKm: checkout.deliveryDistanceKm,
      scheduledAt: checkout.scheduledAt,
      eta,
      freeDeliveryThreshold: FREE_DELIVERY_THRESHOLD,
      deliveryQuoteToken: deliveryQuote.deliveryQuoteToken,
      deliveryQuoteExpiresAt: deliveryQuote.deliveryQuoteExpiresAt,
    });
  } catch (error) {
    return res
      .status(error.statusCode || 500)
      .json({ error: publicError(error, 'Не удалось рассчитать заказ'), code: error.code });
  }
};

const createPayment = async (req, res) => {
  try {
    const { items, promoCode, checkoutId } = req.body || {};
    const { id: customerId, phone } = req.customerAuth;
    if (!CHECKOUT_ID_PATTERN.test(String(checkoutId || ''))) {
      return res.status(400).json({ error: 'Некорректный идентификатор оформления' });
    }

    const requestKey = `${customerId}:${checkoutId}`;
    const ownsFlight = !checkoutPhotoRequests.has(requestKey);
    if (!ownsFlight) {
      try {
        assertExistingPhoto({ pickup_photo_id: checkoutPhotoRequests.get(requestKey) }, req.body);
      } catch (error) {
        // Do not run outer reservation cleanup while the original payment is active.
        return res.status(error.statusCode).json({ error: error.message, code: error.code });
      }
    } else {
      checkoutPhotoRequests.set(requestKey, req.body?.pickupPhotoId?.toLowerCase() || null);
    }
    const paymentFlight = checkoutRequests.run(requestKey, async () => {
      // An existing payment keeps its amount even after the quote or slot expires.
      const existing = await forteWidgetService.existingRequest(customerId, checkoutId);
      if (existing) {
        assertExistingPhoto(existing, req.body);
        if (existing.payment_method !== (req.body?.paymentMethod || 'forte_card')) {
          throw Object.assign(new Error('Оформление связано с другим способом оплаты'), {
            statusCode: 409,
            code: 'PAYMENT_REQUEST_ALREADY_USED',
          });
        }
        if (
          existing.payment_method === 'personal_account' &&
          req.body?.paymentMethod === 'personal_account'
        ) {
          return personalAccount.settleOrder(existing);
        }
        if (existing.payment_method !== 'forte_card') {
          throw Object.assign(new Error('Это оформление уже связано с другим способом оплаты'), {
            statusCode: 409,
          });
        }
        const service =
          existing.provider_payment_system === 'forte_widget' ? forteWidgetService : forteService;
        return service.paymentResponse(existing, req.body?.language || 'ru');
      }
      const cities = await getCitiesWithPoints({
        throwOnError: true,
        applyDeliveryAvailability: false,
      });
      const selection =
        normalizeOrderType(req.body?.orderType ?? req.body?.fulfillmentType) === 'delivery' &&
        req.body?.deliveryQuoteToken
          ? readDeliveryQuoteSelection(req.body.deliveryQuoteToken, { customerId })
          : {};
      const checkout = await resolveCheckout(req.body, cities, {
        ...selection,
        excludeRequestId: checkoutId,
      });
      // Resolve immutable photo ownership before creating any shared money hold.
      checkout.pickupPhotoId = await reserveCheckoutPhoto(
        customerId,
        checkoutId,
        req.body,
        checkout,
      );
      let pricing = await priceOrder(items, promoCode, {
        deliveryFee: checkout.deliveryFee,
        branchId: checkout.branchId,
        customerId,
        orderType: checkout.orderType,
        scheduledAt: checkout.scheduledAt,
        fulfillmentType: checkout.effectiveFulfillmentType,
      });
      ({ pricing } = await priceCheckoutDelivery(
        { checkout, pricing, customerId, customerPhone: phone, requestId: checkoutId },
        {
          phase: 'payment',
          version: req.body?.deliveryQuoteVersion,
          token: req.body?.deliveryQuoteToken,
        },
      ));
      pricing = await priceCheckoutBonus(
        {
          pricing,
          customerId,
          requestId: checkoutId,
          useBonuses: req.body?.useBonuses === true,
          expectedBonusSpent: req.body?.expectedBonusSpent,
        },
        { phase: 'payment' },
      );
      try {
        if (
          req.body?.expectedTotal != null &&
          Math.round(Number(req.body.expectedTotal) * 100) !== Math.round(pricing.total * 100)
        ) {
          throw Object.assign(new Error('Сумма заказа изменилась. Проверьте обновлённый итог.'), {
            statusCode: 409,
            code: 'CHECKOUT_QUOTE_CHANGED',
          });
        }
        await reservePromotionForCheckout(pricing, {
          customerId,
          requestId: checkoutId,
          ttlMinutes: 35,
        });
        await reserveCheckout({
          customerId,
          requestId: checkoutId,
          branchId: checkout.branchId,
          items: pricing.canonicalItems,
          orderType: checkout.effectiveFulfillmentType,
          scheduledAt: checkout.scheduledAt,
          ttlMinutes: 35,
        });
      } catch (error) {
        await releaseCheckoutBonus(pricing, customerId, checkoutId).catch(() => undefined);
        await releasePromotionReservation({ customerId, requestId: checkoutId }).catch(
          () => undefined,
        );
        throw error;
      }
      try {
        const decision =
          req.body?.paymentMethod === 'personal_account'
            ? null
            : await paymentOperations.getForteCheckoutDecision();
        let service =
          req.body?.paymentMethod === 'personal_account'
            ? personalAccount
            : decision.effectiveIntegration === 'widget'
              ? forteWidgetService
              : forteService;
        const checkoutPayload = {
          ...checkout,
          requestId: checkoutId,
        };
        const checkoutOptions = {
          language: req.body?.language || req.headers['accept-language'] || 'ru',
          paymentMethodId: req.body?.savedPaymentMethodId,
          useNewCard: req.body?.useNewCard === true,
        };
        let payment;
        try {
          payment = await service.createCheckout(
            phone,
            pricing,
            customerId,
            checkoutPayload,
            checkoutOptions,
          );
        } catch (error) {
          if (
            service !== forteWidgetService ||
            !forteService.availability() ||
            !isSafeWidgetFallbackError(error)
          ) {
            throw error;
          }
          await paymentOperations.recordWidgetFailure(error);
          service = forteService;
          payment = await service.createCheckout(
            phone,
            pricing,
            customerId,
            checkoutPayload,
            checkoutOptions,
          );
        }
        const order = await service.existingRequest(customerId, checkoutId);
        if (order?.id) {
          await attachOrderReservations(customerId, checkoutId, order.id);
          if (pricing.promotionId) {
            await attachPromotionReservation(customerId, checkoutId, order.id);
          }
          if (order.status === 'paid') await commitOrderReservations(order.id);
        }
        return payment;
      } catch (error) {
        const order = await existingForteRequest(customerId, checkoutId);
        if (!order && !String(error.code || '').endsWith('SAVE_UNKNOWN')) {
          await releaseCheckoutBonus(pricing, customerId, checkoutId).catch(() => undefined);
        }
        await Promise.allSettled([
          releaseCheckoutRequest(customerId, checkoutId),
          releasePromotionReservation({ customerId, requestId: checkoutId }),
          ...(order?.id ? [releasePromotionReservation({ orderId: order.id })] : []),
        ]).then((results) => {
          for (const result of results) {
            if (result.status === 'rejected') {
              console.error('Не удалось освободить резерв ForteBank:', result.reason.message);
            }
          }
        });
        if (order?.status === 'pending') {
          await orderPaymentState
            .updateOrderStatus(order.operation_id, 'expired')
            .catch(() => undefined);
        }
        throw error;
      }
    });
    const result = await paymentFlight.finally(() => {
      if (ownsFlight) checkoutPhotoRequests.delete(requestKey);
    });
    return res.json(result);
  } catch (error) {
    if (
      CHECKOUT_ID_PATTERN.test(String(req.body?.checkoutId || '')) &&
      !String(error.code || '').startsWith('PICKUP_PHOTO_')
    ) {
      await deliveryBudget
        .releaseUnstarted(req.customerAuth.id, req.body.checkoutId)
        .catch(() => {});
    }
    console.error('Ошибка ForteBank createPayment:', error.code || 'UNKNOWN', error.message);
    return res.status(error.statusCode || 500).json({
      error: publicError(error, 'Не удалось создать оплату ForteBank'),
      ...(error.code && { code: error.code }),
      ...(typeof error.retryable === 'boolean' && { retryable: error.retryable }),
    });
  }
};

const checkStatus = async (req, res) => {
  try {
    const operationId = String(req.params.operationId || '');
    const isWidgetOperation = UUID_PATTERN.test(operationId);
    if (!PAYMENT_TOKEN_PATTERN.test(operationId) && !isWidgetOperation) {
      return res.status(400).json({ error: 'Некорректный operationId' });
    }
    const customerId = req.customerAuth.id;
    const service = isWidgetOperation ? forteWidgetService : forteService;
    let order;
    try {
      order = await service.getOrderStatus(operationId, customerId);
    } catch (error) {
      if (error.statusCode !== 404) throw error;
      const accountOrder = await personalAccount.findOrder(operationId, customerId);
      if (!accountOrder) throw error;
      const confirmed =
        accountOrder.status === 'paid'
          ? (await personalAccount.orders.recordPaidOrder(operationId)) || accountOrder
          : accountOrder;
      return res.json(personalAccount.paymentResponse(confirmed));
    }
    if (order.status === 'paid') {
      order = (await service.orderService.recordPaidOrder(operationId)) || order;
    } else if (
      service.availability() &&
      !['failed', 'expired', 'refunded'].includes(order.status)
    ) {
      try {
        await service.syncOrder(order, customerId);
        order = await service.getOrderStatus(operationId, customerId);
      } catch (error) {
        console.error('Ошибка прямой сверки ForteBank:', error.message);
      }
    }
    return res.json({
      ...(req.query?.resume === '1' && order.status === 'pending'
        ? await service.paymentResponse(order, req.query.language || 'ru')
        : {}),
      success: true,
      operationId: String(order.operation_id),
      status: order.status || 'pending',
      paymentStatus: order.status || 'pending',
      fulfillmentStatus: order.fulfillment_status || 'pending',
    });
  } catch (error) {
    return res
      .status(error.statusCode || 500)
      .json({ error: publicError(error, 'Не удалось проверить статус ForteBank') });
  }
};

const checkCheckoutStatus = async (req, res) => {
  try {
    const checkoutId = String(req.params.checkoutId || '');
    if (!CHECKOUT_ID_PATTERN.test(checkoutId)) {
      return res
        .status(400)
        .json({ code: 'INVALID_CHECKOUT_ID', error: 'Некорректное оформление' });
    }
    const order = await forteWidgetService.existingRequest(req.customerAuth.id, checkoutId);
    if (!order) {
      return res
        .status(404)
        .json({ code: 'PAYMENT_CHECKOUT_NOT_FOUND', error: 'Оплата не найдена' });
    }
    if (order.payment_method !== 'forte_card') {
      if (order.payment_method === 'personal_account') {
        const confirmed =
          order.status === 'paid'
            ? (await personalAccount.orders.recordPaidOrder(order.operation_id)) || order
            : order;
        return res.json(personalAccount.paymentResponse(confirmed));
      }
      return res
        .status(409)
        .json({ code: 'PAYMENT_REQUEST_ALREADY_USED', error: 'Другой способ оплаты' });
    }
    return checkStatus({ ...req, params: { operationId: String(order.operation_id) } }, res);
  } catch (error) {
    return res.status(error.statusCode || 500).json({
      error: publicError(error, 'Не удалось проверить оплату'),
      code: error.code || 'PAYMENT_CHECKOUT_CHECK_FAILED',
    });
  }
};

const listPaymentMethods = async (req, res) => {
  try {
    const methods = forteWidgetService.availability()
      ? await forteWidgetService.listPaymentMethods(req.customerAuth.id)
      : [];
    return res.json({ success: true, methods });
  } catch (error) {
    return res
      .status(error.statusCode || 500)
      .json({ error: publicError(error, 'Не удалось загрузить сохранённые карты') });
  }
};

const createCardSetup = async (req, res) => {
  try {
    const decision = await paymentOperations.getForteCheckoutDecision();
    if (decision.effectiveIntegration !== 'widget') {
      throw Object.assign(new Error('Привязка карты временно недоступна'), {
        statusCode: 503,
        code: 'FORTE_WIDGET_CHECKOUT_DISABLED',
      });
    }
    const result = await forteWidgetService.createCardSetup(
      req.customerAuth.id,
      req.customerAuth.phone,
      req.body?.language || req.headers['accept-language'] || 'ru',
    );
    return res.status(201).json(result);
  } catch (error) {
    console.error('Ошибка ForteBank createCardSetup:', error.code || 'UNKNOWN', error.message);
    return res.status(error.statusCode || 500).json({
      error: publicError(error, 'Не удалось начать привязку карты'),
      ...(error.code && { code: error.code }),
      ...(typeof error.retryable === 'boolean' && { retryable: error.retryable }),
    });
  }
};

const checkCardSetupStatus = async (req, res) => {
  try {
    const operationId = String(req.params.operationId || '');
    if (!UUID_PATTERN.test(operationId)) {
      return res.status(400).json({ error: 'Некорректный идентификатор привязки карты' });
    }
    let setup = await forteWidgetService.getCardSetupStatus(operationId, req.customerAuth.id);
    let canResume = false;
    if (
      forteWidgetService.availability() &&
      setup.status !== 'paid' &&
      setup.checkout_token_ciphertext
    ) {
      try {
        const synced = await forteWidgetService.syncCardSetup(setup, req.customerAuth.id);
        setup = await forteWidgetService.getCardSetupStatus(operationId, req.customerAuth.id);
        canResume = synced.canResume === true;
      } catch (error) {
        console.error('Ошибка прямой сверки привязки карты ForteBank:', error.message);
      }
    }
    const state = forteWidgetService.cardSetupStatusResponse(setup, { canResume });
    return res.json({
      ...(req.query?.resume === '1' && state.canResume
        ? await forteWidgetService.cardSetupResponse(setup, req.query.language || 'ru')
        : {}),
      ...state,
    });
  } catch (error) {
    return res
      .status(error.statusCode || 500)
      .json({ error: publicError(error, 'Не удалось проверить привязку карты'), code: error.code });
  }
};

const cancelCardSetup = async (req, res) => {
  try {
    const setup = await forteWidgetService.cancelCardSetup(
      req.params.operationId,
      req.customerAuth.id,
    );
    return res.json(forteWidgetService.cardSetupStatusResponse(setup));
  } catch (error) {
    return res.status(error.statusCode || 500).json({
      error: publicError(error, 'Не удалось закрыть привязку карты'),
      ...(error.code && { code: error.code }),
      ...(typeof error.retryable === 'boolean' && { retryable: error.retryable }),
    });
  }
};

const removePaymentMethod = async (req, res) => {
  try {
    await forteWidgetService.revokePaymentMethod(req.customerAuth.id, req.params.methodId);
    return res.json({ success: true });
  } catch (error) {
    return res
      .status(error.statusCode || 500)
      .json({ error: publicError(error, 'Не удалось удалить сохранённую карту') });
  }
};

const setDefaultPaymentMethod = async (req, res) => {
  try {
    await forteWidgetService.setDefaultPaymentMethod(req.customerAuth.id, req.params.methodId);
    return res.json({ success: true });
  } catch (error) {
    return res
      .status(error.statusCode || 500)
      .json({ error: publicError(error, 'Не удалось выбрать сохранённую карту') });
  }
};

const handleWidgetWebhook = async (req, res) => {
  try {
    forteWidgetService.authenticateWebhook(req.headers, req.rawBody);
    const handled = await require('../services/personal-account-topup.service').handleWebhook(
      req.body,
    );
    if (!handled) await forteWidgetService.handleWebhook(req.body, req.rawBody, req.headers);
    await paymentOperations.recordWebhook('forte_widget', { success: true }).catch(() => undefined);
    return res.status(200).json({ success: true });
  } catch (error) {
    await paymentOperations
      .recordWebhook('forte_widget', {
        success: false,
        errorCode: error.code || 'FORTE_WIDGET_WEBHOOK_FAILED',
      })
      .catch(() => undefined);
    console.error('Ошибка ForteBank Widget webhook:', error.code || 'UNKNOWN', error.message);
    return res.status(error.statusCode || 500).json({
      error: error.statusCode && error.statusCode < 500 ? error.message : 'Webhook failed',
      ...(error.code && { code: error.code }),
    });
  }
};

module.exports = {
  availability,
  cancelCardSetup,
  checkCardSetupStatus,
  checkCheckoutStatus,
  checkStatus,
  createCardSetup,
  createPayment,
  handleWidgetWebhook,
  listPaymentMethods,
  removePaymentMethod,
  setDefaultPaymentMethod,
  quotePayment,
};
