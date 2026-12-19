# Checkout overcharges by $20

- **Severity** High
- **Test case** CART-024
- **Build** Demo store
- **Environment** macOS 26.1
- **Source** 1060 × 704 px

## Steps to reproduce

1. Add two pairs of headphones.
2. Select free shipping.
3. Review the total at checkout.

## Expected

The total should be $198.00.

## Actual

The total is $218.00 with free shipping.

![Annotated screenshot](evidence.png)
