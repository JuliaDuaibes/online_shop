from .account_cli import create_account


def main():
    user = create_account("customer")
    print(f"Customer created: {user.email}")


if __name__ == "__main__":
    main()
